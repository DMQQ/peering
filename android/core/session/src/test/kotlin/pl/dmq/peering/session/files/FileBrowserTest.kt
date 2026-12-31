package pl.dmq.peering.session.files

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.TestScope
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.wire.FileChecksum
import pl.dmq.peering.wire.RemoteDirectoryEntry
import pl.dmq.peering.wire.RemoteFileKind
import pl.dmq.peering.wire.TerminalEvent
import pl.dmq.peering.wire.TerminalRequest
import pl.dmq.peering.wire.toBase64
import kotlin.time.Duration.Companion.seconds

@OptIn(ExperimentalCoroutinesApi::class)
class FileBrowserTest {
    private val scope = "3F2504E0-4F89-41D3-9A0C-0305E82C3301"
    private val sent = mutableListOf<TerminalRequest>()
    private val outbox = ArrayDeque<TerminalRequest>()
    private val written = sortedMapOf<Long, ByteArray>()

    private var host = ScriptedFileHost(folders = emptyMap())
    private var backlog = 0
    private var slowWriter = false
    private val browser = FileBrowser(
        browserID = scope,
        send = { outbox.addLast(it) },
        writeDownloadRange = { offset, bytes ->
            written[offset] = bytes
            if (slowWriter) backlog = TransferLimits.DOWNLOAD_WINDOW
        },
        downloadBacklog = { backlog },
        scope = TestScope(),
        listingPatience = 20.seconds,
        uploadTimeout = { 10.seconds },
    )

    private fun folder(name: String) = RemoteDirectoryEntry(name, isDirectory = true, isSymlink = false, size = 0, permissions = "drwxr-xr-x")

    private fun file(name: String, size: Long = 10) =
        RemoteDirectoryEntry(name, isDirectory = false, isSymlink = false, size = size, permissions = "-rw-r--r--")

    private fun serve() {
        host = ScriptedFileHost(
            folders = mapOf(
                "/Users/me" to listOf(folder("Projects"), file("notes.txt"), file(".env")),
                "/Users/me/Projects" to listOf(file("main.kt")),
            ),
            files = mapOf(
                "/Users/me/notes.txt" to "hello phone".toByteArray(),
                "/Users/me/Projects/big.bin" to ByteArray(100_000) { (it % 251).toByte() },
                "/tmp/archive/Projects.zip" to ByteArray(70_000) { (it % 13).toByte() },
            ),
            archives = mapOf("/Users/me/Projects" to "/tmp/archive/Projects.zip"),
        )
    }

    /** Delivers every queued request to the scripted host and feeds its answers back until nothing is outstanding. */
    private fun pump() {
        while (outbox.isNotEmpty()) {
            val request = outbox.removeFirst()
            sent += request
            host.answer(request).forEach(browser::onEvent)
        }
    }

    @Test
    fun retryingARefusedListingOpensTheScopeAgain() {
        browser.open()
        browser.onEvent(TerminalEvent.BrowseFailure(scope, "/Users/me", "refused"))
        outbox.clear()
        browser.list("/Users/me")
        assertEquals(
            listOf(TerminalRequest.StartBrowser(scope), TerminalRequest.ListDirectory(scope, "/Users/me")),
            outbox.toList(),
        )
    }

    @Test
    fun opensTheScopeThenListsTheHomeFolder() {
        serve()
        browser.open()
        pump()
        assertEquals(
            listOf(TerminalRequest.StartBrowser(scope), TerminalRequest.ListDirectory(scope, null)),
            sent,
        )
        val listing = browser.state.value.listing
        assertEquals("/Users/me", listing?.path)
        assertEquals(listOf("Projects", "notes.txt"), listing?.visibleEntries?.map { it.name })
    }

    @Test
    fun openingAFolderListsItAndUpReturnsToTheParent() {
        serve()
        browser.open()
        pump()
        val projects = browser.state.value.listing!!.visibleEntries.first { it.name == "Projects" }
        browser.openEntry(projects)
        pump()
        assertEquals("/Users/me/Projects", browser.state.value.listing?.path)
        assertEquals(listOf("main.kt"), browser.state.value.listing?.visibleEntries?.map { it.name })

        browser.up()
        pump()
        assertEquals("/Users/me", browser.state.value.listing?.path)
    }

    @Test
    fun upAtTheRootSendsNothing() {
        host = ScriptedFileHost(folders = mapOf("/" to listOf(folder("Users"))))
        browser.open("/")
        pump()
        sent.clear()
        browser.up()
        pump()
        assertEquals(emptyList<TerminalRequest>(), sent)
    }

    @Test
    fun hiddenFilesStayOutOfTheListing() {
        serve()
        browser.open()
        pump()
        val names = browser.state.value.listing?.entries?.map { it.name }
        assertTrue(names!!.contains(".env"))
        assertEquals(false, browser.state.value.listing?.visibleEntries?.any { it.name == ".env" })
    }

    @Test
    fun aFailedListingClearsTheFolderAndShowsTheFailure() {
        serve()
        browser.open()
        pump()
        browser.list("/Users/me/Missing")
        pump()
        assertNull(browser.state.value.listing)
        assertEquals("No such folder", browser.state.value.browseFailure)
        assertEquals(false, browser.state.value.listingLoading)
    }

    @Test
    fun aPreviewLoadsTheFileContents() {
        serve()
        browser.open()
        pump()
        browser.preview("/Users/me/notes.txt")
        pump()
        val preview = browser.state.value.preview
        assertEquals("hello phone", preview?.contents?.decodeToString())
        assertEquals(RemoteFileKind.TEXT, preview?.kind)
        assertTrue(preview?.isComplete == true)
        assertEquals(false, preview?.isTruncated)
    }

    @Test
    fun aPreviewThatCannotBeReadShowsItsFailureOnThatFile() {
        serve()
        browser.open()
        pump()
        browser.preview("/Users/me/gone.txt")
        pump()
        assertEquals("Cannot read that file", browser.state.value.preview?.failure)
        assertEquals("/Users/me", browser.state.value.listing?.path)
    }

    @Test
    fun aPieceThatPastesTheCapIsDroppedAndTheFileSaysItWasCut() {
        browser.preview("/Users/me/big.txt")
        sent.clear()
        outbox.clear()
        val half = ByteArray(FilePreview.TEXT_BYTE_LIMIT / 2 + 1)
        val path = "/Users/me/big.txt"
        browser.onEvent(TerminalEvent.FileContents(scope, path, RemoteFileKind.TEXT, 0, 3L * half.size, half.toBase64(), isLast = false))
        browser.onEvent(TerminalEvent.FileContents(scope, path, RemoteFileKind.TEXT, half.size.toLong(), 3L * half.size, half.toBase64(), isLast = false))
        browser.onEvent(TerminalEvent.FileContents(scope, path, RemoteFileKind.TEXT, 2L * half.size, 3L * half.size, half.toBase64(), isLast = true))
        val preview = browser.state.value.preview
        assertEquals(half.size.toLong(), preview?.contents?.size?.toLong())
        assertTrue(preview?.isTruncated == true)
    }

    @Test
    fun aReadFailureNamingTheOpenPreviewIsShownOnThePreview() {
        serve()
        browser.open()
        pump()
        browser.preview("/Users/me/notes.txt")
        browser.onEvent(TerminalEvent.BrowseFailure(scope, "/Users/me/notes.txt", "Permission denied"))
        assertEquals("Permission denied", browser.state.value.preview?.failure)
        assertEquals("/Users/me", browser.state.value.listing?.path)
    }

    @Test
    fun aDownloadAsksForRangedPiecesAndWritesThemAtTheirOffsets() {
        serve()
        browser.open()
        pump()
        sent.clear()
        browser.download("/Users/me/Projects/big.bin")
        pump()
        assertEquals(
            listOf(0L, 32_768L, 65_536L, 98_304L),
            sent.filterIsInstance<TerminalRequest.ReadRange>().map { it.offset },
        )
        assertEquals(FileTransfer.Finished("/Users/me/Projects/big.bin"), browser.state.value.transfer)
        val assembled = written.values.fold(ByteArray(0)) { acc, piece -> acc + piece }
        assertEquals(100_000, assembled.size)
        assertTrue(assembled.contentEquals(ByteArray(100_000) { (it % 251).toByte() }))
    }

    @Test
    fun readsWaitWhileTheWriterIsBehindAndGoOutOnceItCatchesUp() {
        serve()
        browser.open()
        pump()
        sent.clear()
        slowWriter = true

        browser.download("/Users/me/Projects/big.bin")
        pump()

        assertEquals(listOf(0L), sent.filterIsInstance<TerminalRequest.ReadRange>().map { it.offset })

        slowWriter = false
        backlog = 0
        browser.resumeDownload()
        pump()

        assertEquals(FileTransfer.Finished("/Users/me/Projects/big.bin"), browser.state.value.transfer)
        assertEquals(4, sent.filterIsInstance<TerminalRequest.ReadRange>().size)
    }

    @Test
    fun cancellingADownloadDropsTheReadsHeldBack() {
        serve()
        browser.open()
        pump()
        slowWriter = true
        browser.download("/Users/me/Projects/big.bin")
        pump()

        browser.cancelDownload()
        sent.clear()
        slowWriter = false
        backlog = 0
        browser.resumeDownload()
        pump()

        assertEquals(emptyList<TerminalRequest>(), sent)
    }

    @Test
    fun aLostLinkEndsARunningDownloadAndUpload() = runTest {
        serve()
        browser.open()
        pump()
        browser.download("/Users/me/Projects/big.bin")
        val upload = launch { browser.uploadInto("/Users/me", "up.bin", 10, listOf(ByteArray(4)).iterator()) }
        runCurrent()

        browser.onLinkLost()

        assertTrue(browser.state.value.transfer is FileTransfer.Failed)
        assertTrue((browser.state.value.upload as FileUpload.Failed).reason is UploadFailure.Host)
        upload.join()
    }

    @Test
    fun anUploadTheComputerNeverAnswersFailsAfterTheTimeout() = runTest {
        serve()
        val upload = launch { browser.uploadInto("/Users/me", "up.bin", 4, listOf(ByteArray(4)).iterator()) }
        runCurrent()
        assertTrue(browser.state.value.upload is FileUpload.Running)

        advanceTimeBy(10_001)
        runCurrent()

        assertTrue(browser.state.value.upload is FileUpload.Failed)
        upload.join()
    }

    @Test
    fun aRevokedFileGrantFailsTheUploadInsteadOfThrowing() = runTest {
        serve()
        val revoked = object : Iterator<ByteArray> {
            override fun hasNext() = true

            override fun next(): ByteArray = throw SecurityException("grant revoked")
        }

        browser.uploadInto("/Users/me", "up.bin", 10, revoked)

        assertEquals(
            FileUpload.Failed("/Users/me/up.bin", UploadFailure.Unreadable),
            browser.state.value.upload,
        )
    }

    @Test
    fun aFolderDownloadZipsOnTheMacThenReadsTheArchive() {
        serve()
        browser.open()
        pump()
        sent.clear()
        browser.downloadFolder("/Users/me/Projects")
        pump()
        assertEquals(TerminalRequest.ArchiveFolder(scope, "/Users/me/Projects"), sent.first())
        assertEquals("/tmp/archive/Projects.zip", sent.filterIsInstance<TerminalRequest.ReadRange>().first().path)
        assertEquals(FileTransfer.Finished("/Users/me/Projects"), browser.state.value.transfer)
    }

    @Test
    fun aTransferFailureEndsTheDownloadWithTheHostsMessage() {
        serve()
        browser.open()
        pump()
        browser.download("/Users/me/missing.bin")
        pump()
        assertEquals(
            FileTransfer.Failed("/Users/me/missing.bin", DownloadFailure.Transfer("Cannot read that file")),
            browser.state.value.transfer,
        )
    }

    @Test
    fun anEmptyPieceBeforeTheDeclaredSizeIsAShortRead() {
        browser.download("/Users/me/short.bin")
        sent.clear()
        outbox.clear()
        browser.onEvent(TerminalEvent.FileRange(scope, "/Users/me/short.bin", 0, 500, data = ""))
        assertEquals(
            FileTransfer.Failed("/Users/me/short.bin", DownloadFailure.ShortRead),
            browser.state.value.transfer,
        )
        assertTrue(written.isEmpty())
    }

    @Test
    fun aFileOverTheDownloadLimitIsRefusedBeforeAnyPieceIsWritten() {
        browser.download("/Users/me/huge.bin")
        sent.clear()
        outbox.clear()
        val oneOver = TransferLimits.MAXIMUM_DOWNLOAD_BYTES + 1
        browser.onEvent(TerminalEvent.FileRange(scope, "/Users/me/huge.bin", 0, oneOver, data = "AA=="))
        assertEquals(FileTransfer.Failed("/Users/me/huge.bin", DownloadFailure.TooLarge), browser.state.value.transfer)
        assertTrue(written.isEmpty())
        assertEquals(emptyList<TerminalRequest>(), sent)
    }

    @Test
    fun cancellingADownloadIgnoresLaterPieces() {
        serve()
        browser.open()
        pump()
        browser.download("/Users/me/Projects/big.bin")
        browser.cancelDownload()
        outbox.clear()
        browser.onEvent(TerminalEvent.FileRange(scope, "/Users/me/Projects/big.bin", 0, 100_000, data = "AA=="))
        assertEquals(FileTransfer.Idle, browser.state.value.transfer)
        assertTrue(written.isEmpty())
    }

    @Test
    fun aReplyThatEchoesTheScopeInAnotherCaseIsTaken() {
        browser.onEvent(TerminalEvent.Directory(scope.lowercase(), "/Users/me", emptyList(), truncated = false))
        assertEquals("/Users/me", browser.state.value.listing?.path)
    }

    @Test
    fun eventsForAnotherScopeAreIgnored() {
        browser.onEvent(TerminalEvent.Directory("someone-else", "/", emptyList(), truncated = false))
        assertNull(browser.state.value.listing)
    }

    @Test
    fun savingEditedTextSendsItWithItsChecksumAndKeepsItOnScreen() = runTest {
        serve()
        browser.open()
        pump()
        browser.preview("/Users/me/notes.txt")
        pump()
        val text = "changed".toByteArray()
        val saving = launch { browser.save("/Users/me/notes.txt", text) }
        runCurrent()
        val begin = outbox.filterIsInstance<TerminalRequest.BeginWrite>().single()
        assertEquals(FileChecksum.of(text), begin.md5)
        assertEquals(FileUpload.Idle, browser.state.value.upload)
        pump()
        runCurrent()
        assertTrue(saving.isCompleted)
        assertNull(browser.state.value.save)
        assertEquals("changed", browser.state.value.preview?.contents?.decodeToString())
    }

    @Test
    fun aRefusedSaveKeepsItsReason() = runTest {
        serve()
        browser.open()
        pump()
        host.refusals["/Users/me/notes.txt"] = "Read only"
        val saving = launch { browser.save("/Users/me/notes.txt", "x".toByteArray()) }
        runCurrent()
        pump()
        runCurrent()
        assertTrue(saving.isCompleted)
        assertEquals("Read only", browser.state.value.save?.failure)
    }

    @Test
    fun aFolderIsMadeAwayFromTheScreenAndARefusalIsNotShownTwice() = runTest {
        serve()
        browser.open()
        pump()
        host.refusals["/Users/me/Projects/no"] = "Exists"
        val results = mutableListOf<Boolean>()
        val making = launch {
            results += browser.makeFolder("/Users/me/Projects/yes")
            results += browser.makeFolder("/Users/me/Projects/no")
        }
        repeat(3) {
            runCurrent()
            pump()
        }
        runCurrent()
        assertTrue(making.isCompleted)
        assertEquals(listOf(true, false), results)
        assertNull(browser.state.value.changes.failure)
    }
}
