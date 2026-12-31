package pl.dmq.peering.session.files

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlin.time.Duration
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.yield
import kotlinx.coroutines.flow.asStateFlow
import pl.dmq.peering.wire.RemoteDirectoryEntry
import pl.dmq.peering.wire.RemoteEntryKind
import pl.dmq.peering.wire.RemoteFileOperation
import pl.dmq.peering.wire.TerminalEvent
import pl.dmq.peering.wire.TerminalRequest
import java.util.UUID

/**
 * The file browser of one Mac, driven by its events and the user's intents. Download bytes go to
 * [writeDownloadRange] in the order the plan accepts them, so the caller owns the file and its cleanup on failure.
 */
class FileBrowser(
    internal val browserID: String = UUID.randomUUID().toString().uppercase(),
    internal val send: (TerminalRequest) -> Unit,
    private val writeDownloadRange: (offset: Long, bytes: ByteArray) -> Unit,
    private val scope: CoroutineScope,
    private val listingPatience: Duration,
    private val downloadBacklog: () -> Int = { 0 },
    private val uploadTimeout: (totalBytes: Long) -> Duration = TransferLimits::uploadTimeout,
) {
    internal val mutableState = MutableStateFlow(FileBrowserState())
    private val heldReads = ArrayDeque<TerminalRequest>()
    private var listingWatch: Job? = null

    val state: StateFlow<FileBrowserState> = mutableState.asStateFlow()

    /** Opens the scope on the Mac, then lists [initialPath], or the home folder when it is null. */
    fun open(initialPath: String? = null) {
        send(TerminalRequest.StartBrowser(browserID))
        list(initialPath)
    }

    /** The scope is opened again each time: the Mac drops a phone's oldest scope when it redials often. */
    fun search(query: String) {
        mutableState.update { it.copy(search = FileSearch(query)) }
        send(TerminalRequest.StartBrowser(browserID))
        send(TerminalRequest.SearchFiles(browserID, query))
    }

    fun list(path: String?) {
        // A refused listing may mean the Mac dropped this scope, so the retry opens it again.
        if (mutableState.value.browseFailure != null) send(TerminalRequest.StartBrowser(browserID))
        commit(FileBrowserIntents.list(browserID, mutableState.value, path))
    }

    fun openEntry(entry: RemoteDirectoryEntry) =
        commit(FileBrowserIntents.openEntry(browserID, mutableState.value, entry))

    fun up() = commit(FileBrowserIntents.up(browserID, mutableState.value))

    fun preview(path: String) = commit(FileBrowserIntents.preview(browserID, mutableState.value, path))

    fun closePreview() = commit(FileBrowserIntents.closePreview(mutableState.value))

    fun download(path: String) {
        commit(FileBrowserIntents.download(browserID, mutableState.value, path, isFolder = false))
    }

    fun downloadFolder(path: String) {
        commit(FileBrowserIntents.download(browserID, mutableState.value, path, isFolder = true))
    }

    fun cancelDownload() = commit(FileBrowserIntents.cancelDownload(mutableState.value))

    /** The writer found the finished file does not match the Mac's checksum, so the download ends as failed. */
    fun reportCorruptDownload() = mutableState.update { state ->
        val transfer = state.transfer
        if (transfer is FileTransfer.Finished) {
            state.copy(transfer = FileTransfer.Failed(transfer.sourcePath, DownloadFailure.Corrupt))
        } else {
            state
        }
    }

    /** Makes [name] in the folder on screen. A name the computer would refuse is not sent. */
    fun create(name: String, kind: RemoteEntryKind) = changeInFolder {
        if (RemoteFileName.isValid(name)) listOf(RemoteFileOperation.Create(FilePath.child(it, name), kind)) else emptyList()
    }

    fun rename(entry: RemoteDirectoryEntry, to: String) = changeInFolder {
        if (RemoteFileName.isValid(to) && to != entry.name) {
            listOf(RemoteFileOperation.Rename(FilePath.child(it, entry.name), to))
        } else {
            emptyList()
        }
    }

    /** Deletes [entries] one after another; the folder is listed again when the last one is answered. */
    fun delete(entries: List<RemoteDirectoryEntry>) = changeInFolder { folder ->
        entries.map { RemoteFileOperation.Delete(FilePath.child(folder, it.name)) }
    }

    fun dismissFailures() = commit(FileChangeReducer.dismissFailures(mutableState.value))

    /**
     * Sends [pieces] as a file called [name] in the folder on screen and returns once the computer has answered or
     * the upload was cancelled. Reading a piece may block, so call it off the main thread.
     */
    suspend fun upload(name: String, totalBytes: Long, pieces: Iterator<ByteArray>, md5: String? = null) {
        val folder = mutableState.value.listing?.path ?: return
        sendFile(folder, name, totalBytes, pieces, md5)
    }

    /**
     * Sends [pieces] as a file called [name] in [folder], which need not be the one on screen: an agent chat sends
     * attachments to its own folder. The browsing scope is opened first, since no folder was listed to open it.
     */
    suspend fun uploadInto(folder: String, name: String, totalBytes: Long, pieces: Iterator<ByteArray>, md5: String? = null) {
        if (mutableState.value.upload is FileUpload.Running) return
        send(TerminalRequest.StartBrowser(browserID))
        sendFile(folder, name, totalBytes, pieces, md5)
    }

    private suspend fun sendFile(folder: String, name: String, totalBytes: Long, pieces: Iterator<ByteArray>, md5: String?) {
        if (mutableState.value.upload is FileUpload.Running) return
        val path = FilePath.child(folder, name)
        val refusal = when {
            !RemoteFileName.isValid(name) -> UploadFailure.InvalidName
            totalBytes > TransferLimits.MAXIMUM_PHONE_UPLOAD_BYTES -> UploadFailure.TooLarge
            else -> null
        }
        if (refusal != null) return setUpload(FileUpload.Failed(path, refusal))
        setUpload(FileUpload.Running(path, 0, totalBytes))
        try {
            coroutineScope {
                val watchdog = launch {
                    delay(uploadTimeout(totalBytes))
                    failUpload(path, UploadFailure.Host(UPLOAD_TIMED_OUT))
                }
                try {
                    for (request in UploadPlan.requests(browserID, path, totalBytes, counting(path, totalBytes, pieces), md5)) {
                        if (mutableState.value.upload !is FileUpload.Running) return@coroutineScope
                        send(request)
                        yield()
                    }
                    mutableState.first { it.upload !is FileUpload.Running }
                } finally {
                    watchdog.cancel()
                }
            }
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (failure: Exception) {
            // A provider that lost its grant throws SecurityException, not IOException.
            failUpload(path, UploadFailure.Unreadable)
        }
    }

    /** The link dropped: an upload or download waiting on the computer's answers can no longer get them. */
    fun onLinkLost() {
        heldReads.clear()
        val upload = mutableState.value.upload
        if (upload is FileUpload.Running) failUpload(upload.path, UploadFailure.Host(LINK_LOST))
        mutableState.update { state ->
            val transfer = state.transfer
            if (transfer is FileTransfer.Running) {
                state.copy(transfer = FileTransfer.Failed(transfer.plan.sourcePath, DownloadFailure.Transfer(LINK_LOST)))
            } else {
                state
            }
        }
    }

    /** The writer caught up, so reads held back for it can go out. Call it on the same thread as the other methods. */
    fun resumeDownload() {
        if (mutableState.value.transfer !is FileTransfer.Running) return heldReads.clear()
        while (heldReads.isNotEmpty() && downloadBacklog() < TransferLimits.DOWNLOAD_WINDOW) send(heldReads.removeFirst())
    }

    private fun failUpload(path: String, failure: UploadFailure) = mutableState.update { state ->
        val upload = state.upload
        if (upload is FileUpload.Running && upload.path == path) state.copy(upload = FileUpload.Failed(path, failure)) else state
    }

    /** The phone could not open [name] to send it. */
    fun reportUnreadable(name: String) {
        val folder = mutableState.value.listing?.path ?: return
        setUpload(FileUpload.Failed(FilePath.child(folder, name), UploadFailure.Unreadable))
    }

    fun cancelUpload() {
        if (mutableState.value.upload is FileUpload.Running) setUpload(FileUpload.Idle)
        mutableState.update { it.copy(folderUpload = null) }
    }

    fun onEvent(event: TerminalEvent) {
        commit(FileBrowserReducer.onEvent(browserID, mutableState.value, event))
    }

    private inline fun changeInFolder(operations: (folder: String) -> List<RemoteFileOperation>) {
        val folder = mutableState.value.listing?.path ?: return
        commit(FileChangeReducer.start(browserID, mutableState.value, operations(folder)))
    }

    private fun setUpload(upload: FileUpload) = mutableState.update { it.copy(upload = upload) }

    private fun counting(path: String, totalBytes: Long, pieces: Iterator<ByteArray>) = object : Iterator<ByteArray> {
        var sent = 0L

        override fun hasNext() = pieces.hasNext()

        override fun next(): ByteArray = pieces.next().also {
            sent += it.size
            mutableState.update { state ->
                if (state.upload is FileUpload.Running) state.copy(upload = FileUpload.Running(path, sent, totalBytes)) else state
            }
        }
    }

    internal fun commit(step: FileBrowserStep) {
        mutableState.value = step.state
        if (step.state.transfer !is FileTransfer.Running) heldReads.clear()
        step.piece?.let { writeDownloadRange(it.offset, it.bytes) }
        if (step.requests.any { it is TerminalRequest.ListDirectory }) watchListing()
        step.requests.forEach(::dispatch)
    }

    /** Nothing answers a request lost with its connection, and the page waited on it for good. */
    private fun watchListing() {
        listingWatch?.cancel()
        listingWatch = scope.launch {
            delay(listingPatience)
            mutableState.update {
                if (it.listingLoading) it.copy(listing = null, listingLoading = false, browseFailure = FileBrowserState.UNANSWERED) else it
            }
        }
    }

    /** A read waits while the writer is behind, so a slow destination holds the window shut instead of filling memory. */
    private fun dispatch(request: TerminalRequest) {
        val isRead = request is TerminalRequest.ReadRange
        if (isRead && (heldReads.isNotEmpty() || downloadBacklog() >= TransferLimits.DOWNLOAD_WINDOW)) {
            heldReads.addLast(request)
        } else {
            send(request)
        }
    }

    private companion object {
        const val LINK_LOST = "The connection to the computer was lost."
        const val UPLOAD_TIMED_OUT = "The computer did not confirm the file in time."
    }
}
