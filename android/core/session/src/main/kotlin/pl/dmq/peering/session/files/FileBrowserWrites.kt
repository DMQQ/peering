package pl.dmq.peering.session.files

import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.withTimeoutOrNull
import pl.dmq.peering.wire.FileChecksum
import pl.dmq.peering.wire.RemoteEntryKind
import pl.dmq.peering.wire.RemoteFileOperation
import pl.dmq.peering.wire.TerminalRequest
import kotlin.time.Duration.Companion.seconds

private val ANSWER_TIMEOUT = 30.seconds
private const val SAVE_TIMED_OUT = "The computer did not confirm the file in time."

/** Makes the folder at [path], which need not be on screen, and returns once the computer answered; false when it did not make it. */
suspend fun FileBrowser.makeFolder(path: String): Boolean {
    state.first { !it.changes.isRunning }
    startScope()
    commit(FileChangeReducer.start(browserID, state.value, listOf(RemoteFileOperation.Create(path, RemoteEntryKind.FOLDER))))
    val answered = withTimeoutOrNull(ANSWER_TIMEOUT) { state.first { !it.changes.isRunning } } ?: return false
    val made = answered.changes.failure == null
    // The run reports what it could not make itself, so the change banner would say it twice.
    if (!made) dismissFailures()
    return made
}

/** Writes [bytes] over the file at [path] and returns once the computer answered; the outcome is in [FileBrowserState.save]. */
suspend fun FileBrowser.save(path: String, bytes: ByteArray) {
    if (state.value.save?.isSaving == true) return
    startScope()
    mutableState.update { it.copy(save = FileSave(path, bytes)) }
    UploadPlan.requests(browserID, path, bytes.size.toLong(), pieces(bytes), FileChecksum.of(bytes)).forEach(send)
    withTimeoutOrNull(ANSWER_TIMEOUT) { state.first { it.save?.isSaving != true } }
        ?: mutableState.update { state -> state.copy(save = state.save?.copy(isSaving = false, failure = SAVE_TIMED_OUT)) }
}

/** [path] was saved from a copy already on the phone, so it ends as a finished download does. */
fun FileBrowser.reportDownloaded(path: String) = mutableState.update { it.copy(transfer = FileTransfer.Finished(path)) }

/** The progress of a folder being sent, or null to clear it. */
fun FileBrowser.reportFolderUpload(progress: FolderUploadProgress?) = mutableState.update { it.copy(folderUpload = progress) }

/** Asks for the open file again after silence: the computer drops a phone's scope when it redials, and a lost read looks like a slow one. */
fun FileBrowser.retryPreview(path: String) {
    startScope()
    preview(path)
}

private fun FileBrowser.startScope() = send(TerminalRequest.StartBrowser(browserID))

private fun pieces(bytes: ByteArray): Iterator<ByteArray> =
    (bytes.indices step TransferLimits.UPLOAD_CHUNK_BYTES)
        .map { bytes.copyOfRange(it, minOf(bytes.size, it + TransferLimits.UPLOAD_CHUNK_BYTES)) }
        .iterator()
