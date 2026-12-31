package pl.dmq.peering.feature.files

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.files.DirectoryModel
import pl.dmq.peering.session.files.FileBrowserState
import pl.dmq.peering.session.files.FolderArrangement
import pl.dmq.peering.session.files.FolderMemory
import pl.dmq.peering.session.files.FolderWait
import pl.dmq.peering.session.ports.KeyValueStore

class FileListPresenterTest {
    private fun listing(path: String, vararg entries: pl.dmq.peering.wire.RemoteDirectoryEntry, truncated: Boolean = false) =
        DirectoryModel(path = path, entries = entries.toList(), isTruncated = truncated)

    private fun presenter(port: FakeFileBrowsingPort) =
        FileListPresenter(port, CoroutineScope(UnconfinedTestDispatcher()))

    @Test
    fun noListingYetIsLoading() = runTest {
        assertEquals(FileListStatus.LOADING, presenter(FakeFileBrowsingPort()).ui.value.status)
    }

    @Test
    fun aListingShowsItsEntriesAsContent() = runTest {
        val port = FakeFileBrowsingPort(FileBrowserState(listing = listing("/Users/me", file("a.txt"), folder("Docs"))))
        val ui = presenter(port).ui.value
        assertEquals(FileListStatus.CONTENT, ui.status)
        assertEquals(listOf("a.txt", "Docs"), ui.entries.map { it.name })
    }

    @Test
    fun aFolderWithOnlyDotfilesIsEmptyUntilHiddenFilesAreShown() = runTest {
        val port = FakeFileBrowsingPort(FileBrowserState(listing = listing("/Users/me", file(".env"))))
        val presenter = presenter(port)
        assertEquals(FileListStatus.ALL_HIDDEN, presenter.ui.value.status)
        presenter.toggleHidden()
        assertEquals(FileListStatus.CONTENT, presenter.ui.value.status)
        assertTrue(presenter.ui.value.showsHidden)
    }

    @Test
    fun aFailedListingIsAnErrorWithTheMacsText() = runTest {
        val port = FakeFileBrowsingPort(FileBrowserState(browseFailure = "Permission denied"))
        val ui = presenter(port).ui.value
        assertEquals(FileListStatus.ERROR, ui.status)
        assertEquals("Permission denied", ui.failure)
    }

    @Test
    fun tryingAgainAsksForTheFolderThatFailedAndNotForHome() = runTest {
        val port = FakeFileBrowsingPort(FileBrowserState(browseFailure = "Permission denied", askedPath = "/Users/me/Work"))
        presenter(port).refresh()
        assertEquals(listOf("list:/Users/me/Work"), port.calls)
    }

    /** Only a Mac asks its owner about a folder, never a server. */
    @Test
    fun aSlowFolderIsExplainedOnlyOnAComputer() = runTest {
        val waiting = FileBrowserState(listingLoading = true, askedPath = "/Users/me/Desktop")
        assertEquals(FolderWait.MAY_NEED_PERMISSION, presenter(FakeFileBrowsingPort(waiting)).ui.value.wait)
        val server = object : FileBrowsingPort by FakeFileBrowsingPort(waiting) {
            override val deletesToTrash = false
        }
        assertNull(FileListPresenter(server, CoroutineScope(UnconfinedTestDispatcher())).ui.value.wait)
    }

    @Test
    fun aListingWhileRefreshingKeepsTheOldEntriesOnScreen() = runTest {
        val port = FakeFileBrowsingPort(FileBrowserState(listing = listing("/a", file("old.txt")), listingLoading = true))
        val ui = presenter(port).ui.value
        assertEquals(FileListStatus.CONTENT, ui.status)
        assertTrue(ui.isRefreshing)
        assertEquals(listOf("old.txt"), ui.entries.map { it.name })
    }

    @Test
    fun breadcrumbsAndUpFollowTheListingPath() = runTest {
        val port = FakeFileBrowsingPort(FileBrowserState(listing = listing("/Users/me/Work")))
        val ui = presenter(port).ui.value
        assertEquals(listOf("/", "Users", "me", "Work"), ui.breadcrumbs.map { it.title })
        assertTrue(ui.canGoUp)
    }

    @Test
    fun aRootHasNothingAbove() = runTest {
        val port = FakeFileBrowsingPort(FileBrowserState(listing = listing("/")))
        val presenter = presenter(port)
        assertFalse(presenter.ui.value.canGoUp)
        presenter.up()
        assertTrue(port.calls.isEmpty())
    }

    @Test
    fun backGoesUpAFolderAndReportsARootAsNothingLeft() = runTest {
        val inside = FakeFileBrowsingPort(FileBrowserState(listing = listing("/a/b")))
        assertTrue(presenter(inside).back())
        assertEquals(listOf("up"), inside.calls)
        val root = FakeFileBrowsingPort(FileBrowserState(listing = listing("/")))
        assertFalse(presenter(root).back())
    }

    @Test
    fun backClearsASearchBeforeLeavingTheFolder() = runTest {
        val port = FakeFileBrowsingPort(FileBrowserState(listing = listing("/a/b")))
        val presenter = presenter(port)
        presenter.setQuery("x")
        assertTrue(presenter.back())
        assertEquals("", presenter.ui.value.query)
        assertTrue(port.calls.isEmpty())
    }

    @Test
    fun sortingReordersWithoutAskingTheMac() = runTest {
        val port = FakeFileBrowsingPort(FileBrowserState(listing = listing("/a", file("small", size = 1), file("big", size = 9))))
        val presenter = presenter(port)
        presenter.setArrangement(FolderArrangement(order = FolderArrangement.Order.SIZE, descending = true))
        assertEquals(listOf("big", "small"), presenter.ui.value.entries.map { it.name })
        assertTrue(port.calls.isEmpty())
    }

    @Test
    fun truncationIsReportedFromTheListing() = runTest {
        val port = FakeFileBrowsingPort(FileBrowserState(listing = listing("/a", file("x"), truncated = true)))
        assertTrue(presenter(port).ui.value.isTruncated)
    }

    @Test
    fun openingAndNavigatingGoThroughThePort() = runTest {
        val port = FakeFileBrowsingPort(FileBrowserState(listing = listing("/a/b", folder("c"))))
        val presenter = presenter(port)
        presenter.tap(presenter.ui.value.entries.single())
        presenter.goTo("/a")
        presenter.refresh()
        presenter.up()
        assertEquals(listOf("openEntry:c", "list:/a", "list:/a/b", "up"), port.calls)
    }

    private class MapStore : KeyValueStore {
        val values = mutableMapOf<String, String>()

        override fun read(key: String) = values[key]

        override fun write(key: String, value: String) {
            values[key] = value
        }
    }

    private fun plain(port: FakeFileBrowsingPort, memory: FolderMemory) =
        FileListPresenter(port, CoroutineScope(UnconfinedTestDispatcher()), PlainBrowsing({ "mac-studio" }, memory))

    @Test
    fun aNewFolderClearsTheSearchAndTheFiltersButKeepsTheOrder() = runTest {
        val port = FakeFileBrowsingPort(FileBrowserState(listing = listing("/a", file("x"))))
        val presenter = presenter(port)
        presenter.setArrangement(FolderArrangement(order = FolderArrangement.Order.KIND, modifiedToday = true, largeOnly = true))
        presenter.setQuery("x")
        port.browser.value = FileBrowserState(listing = listing("/a/b"))
        assertEquals("", presenter.ui.value.query)
        assertEquals(FolderArrangement(order = FolderArrangement.Order.KIND), presenter.ui.value.arrangement)
    }

    @Test
    fun eachReasonForAnEmptyListIsToldApart() = runTest {
        val port = FakeFileBrowsingPort(FileBrowserState(listing = listing("/a")))
        val presenter = presenter(port)
        assertEquals(FileListStatus.EMPTY, presenter.ui.value.status)
        port.browser.value = FileBrowserState(listing = listing("/a", file("Café"), file(".cache"), file(".cafe")))
        presenter.setQuery("cafe")
        assertEquals(listOf("Café"), presenter.ui.value.entries.map { it.name })
        presenter.setQuery("ca")
        presenter.setArrangement(FolderArrangement(largeOnly = true))
        assertEquals(FileListStatus.NO_MATCH, presenter.ui.value.status)
        assertEquals(2, presenter.ui.value.hiddenMatches)
        presenter.setQuery("")
        assertEquals(FileListStatus.FILTERED, presenter.ui.value.status)
        presenter.setArrangement(FolderArrangement())
        port.browser.value = FileBrowserState(listing = listing("/a", file(".cache")))
        assertEquals(FileListStatus.ALL_HIDDEN, presenter.ui.value.status)
    }

    @Test
    fun thePlainBrowserStopsAtTheHomeFolderAndTheShellsDoesNot() = runTest {
        val port = FakeFileBrowsingPort(FileBrowserState(listing = listing("/Users/me")))
        val home = plain(port, FolderMemory(MapStore()))
        assertFalse(home.ui.value.canGoUp)
        assertFalse(home.back())
        assertTrue(home.ui.value.breadcrumbs.isEmpty())
        assertTrue(presenter(port).ui.value.canGoUp)
    }

    @Test
    fun aListedFolderIsRememberedAndReopened() = runTest {
        val memory = FolderMemory(MapStore())
        val port = FakeFileBrowsingPort()
        plain(port, memory)
        port.browser.value = FileBrowserState(listing = listing("/Users/me/Work"))
        val next = FakeFileBrowsingPort()
        plain(next, memory).start()
        assertEquals(listOf("open:/Users/me/Work"), next.calls)
    }

    @Test
    fun aRememberedFolderThatCannotBeListedIsForgottenForHome() = runTest {
        val memory = FolderMemory(MapStore())
        memory.remember("/Users/me/Gone", "mac-studio")
        val port = FakeFileBrowsingPort()
        plain(port, memory).start()
        port.browser.value = FileBrowserState(browseFailure = "No such folder")
        assertEquals(listOf("open:/Users/me/Gone", "list:null"), port.calls)
        assertEquals(null, memory.folder("mac-studio"))
    }
}
