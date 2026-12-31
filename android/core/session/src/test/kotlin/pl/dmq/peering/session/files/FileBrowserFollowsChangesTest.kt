package pl.dmq.peering.session.files

import kotlinx.coroutines.test.TestScope
import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.wire.RemoteDirectoryEntry
import pl.dmq.peering.wire.TerminalEvent
import pl.dmq.peering.wire.TerminalRequest
import kotlin.time.Duration.Companion.seconds

/** The computer answers a rename or a delete after the person has already walked on. */
class FileBrowserFollowsChangesTest {
    private val sent = mutableListOf<TerminalRequest>()
    private val docs = folder("Docs")
    private val music = folder("Music")
    private val browser = FileBrowser(
        browserID = SCOPE,
        send = { sent += it },
        writeDownloadRange = { _, _ -> },
        scope = TestScope(),
        listingPatience = 20.seconds,
    ).also {
        it.open(HOME)
        it.onEvent(listed(HOME, docs, music))
        sent.clear()
    }

    private fun folder(name: String) = RemoteDirectoryEntry(name, isDirectory = true, isSymlink = false, size = 0, permissions = "drwxr-xr-x")

    private fun listed(path: String, vararg entries: RemoteDirectoryEntry) = TerminalEvent.Directory(SCOPE, path, entries.toList(), truncated = false)

    private fun done(path: String) = browser.onEvent(TerminalEvent.FileOperationDone(SCOPE, path, ""))

    private val asked get() = sent.filterIsInstance<TerminalRequest.ListDirectory>().map { it.path }

    @Test
    fun aBrowserInsideAFolderThatIsRenamedMovesToTheNewName() {
        browser.rename(docs, "Papers")
        browser.openEntry(docs)
        browser.onEvent(listed("$HOME/Docs"))

        done("$HOME/Docs")

        assertEquals(listOf("$HOME/Docs", "$HOME/Papers"), asked)
    }

    @Test
    fun aFolderDeletedWhileItIsBeingOpenedGivesWayToItsParent() {
        browser.delete(listOf(docs))
        browser.openEntry(docs)
        browser.onEvent(TerminalEvent.BrowseFailure(SCOPE, "$HOME/Docs", "No such folder"))

        done("$HOME/Docs")

        assertEquals(listOf("$HOME/Docs", HOME), asked)
    }

    @Test
    fun aFolderDeletedAsOneOfSeveralIsLeftBeforeTheNextOneIsAnswered() {
        browser.delete(listOf(docs, music))
        browser.openEntry(docs)
        browser.onEvent(listed("$HOME/Docs"))

        done("$HOME/Docs")

        assertEquals(listOf("$HOME/Docs", HOME), asked)
        assertEquals(2, sent.count { it is TerminalRequest.ChangeFile })
    }

    @Test
    fun aChangeElsewhereDoesNotPullTheBrowserBackFromTheFolderItIsOpening() {
        browser.delete(listOf(docs))
        browser.openEntry(music)

        done("$HOME/Docs")

        assertEquals(listOf("$HOME/Music"), asked)
    }

    private companion object {
        const val SCOPE = "3F2504E0-4F89-41D3-9A0C-0305E82C3301"
        const val HOME = "/Users/me"
    }
}
