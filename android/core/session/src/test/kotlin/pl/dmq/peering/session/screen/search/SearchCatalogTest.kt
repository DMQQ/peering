package pl.dmq.peering.session.screen.search

import org.junit.Test
import org.junit.Assert.assertEquals
import pl.dmq.peering.wire.CaptureSource
import pl.dmq.peering.wire.CaptureSourceDescriptor
import pl.dmq.peering.wire.CaptureSourceKind
import pl.dmq.peering.wire.Modifiers
import pl.dmq.peering.wire.PixelSize
import pl.dmq.peering.wire.SpaceDisplay

class SearchCatalogTest {
    private val labels = SearchLabels(
        running = "Running",
        desktop = { "Desktop $it" },
        actionTitle = { it },
        systemSearch = "Mac Spotlight",
        lock = "Lock",
    )

    private fun source(source: CaptureSource, title: String, bundle: String? = null) = CaptureSourceDescriptor(
        id = source.stableId,
        kind = CaptureSourceKind.WINDOW,
        title = title,
        bundleIdentifier = bundle,
        source = source,
        pixelSize = PixelSize(10.0, 10.0),
    )

    private fun entries(input: SearchInput) = SearchCatalog.entries(input, labels)

    @Test
    fun aRunningAppIsRaisedAndNotListedAgainAsInstalled() {
        val input = SearchInput(
            running = listOf(source(CaptureSource.Application(7), "Safari", "safari")),
            installed = listOf(SearchApp("safari", "Safari"), SearchApp("notes", "Notes")),
        )
        val apps = entries(input).filter { it.item.kind == SearchKind.APPS }
        assertEquals(listOf("app:safari", "app:notes"), apps.map { it.item.id })
        assertEquals("Running", apps[0].item.subtitle)
        assertEquals(SearchAction.Raise(CaptureSource.Application(7), "safari"), apps[0].action)
        assertEquals(SearchAction.Launch("notes"), apps[1].action)
    }

    @Test
    fun desktopsAreOfferedOnlyForAScreenThatHasMoreThanOne() {
        val input = SearchInput(desktops = listOf(SpaceDisplay(1, 2, 1, emptyList()), SpaceDisplay(2, 1, 1, emptyList())))
        val desktops = entries(input).filter { it.action is SearchAction.Desktop }
        assertEquals(listOf("space:1:1", "space:1:2"), desktops.map { it.item.id })
        assertEquals(SearchAction.Desktop(1, 2), desktops[1].action)
    }

    @Test
    fun chatsAndTerminalsOpenThemselvesAndAChatShowsItsFolder() {
        val input = SearchInput(chats = listOf(SearchChat("c", "Fix it", "/Users/a/project")), terminals = listOf("t" to "zsh"))
        val own = entries(input).filter { it.item.kind == SearchKind.PEERING }
        assertEquals(listOf("project", null), own.map { it.item.subtitle })
        assertEquals(listOf(SearchAction.OpenChat("c"), SearchAction.OpenTerminal("t")), own.map { it.action })
    }

    @Test
    fun aWindowsHostHasNoMissionControlAndSearchesWithItsOwnKey() {
        val mac = entries(SearchInput()).associate { it.item.id to it.action }
        val windows = entries(SearchInput(windowsHost = true)).associate { it.item.id to it.action }
        assertEquals(SearchAction.Press(126, Modifiers.CONTROL), mac["action:general.missioncontrol"])
        assertEquals(null, windows["action:general.missioncontrol"])
        assertEquals(SearchAction.Press(49, Modifiers.COMMAND), mac["action:mac-spotlight"])
        assertEquals(SearchAction.Press(256, 0L), windows["action:mac-spotlight"])
    }

    @Test
    fun quitIsAskedAboutAndLockClosesTheList() {
        val actions = entries(SearchInput()).filter { it.item.kind == SearchKind.ACTIONS }
        assertEquals(SearchAction.Quit, actions.single { it.item.id == "action:general.quit" }.action)
        assertEquals(SearchAction.Lock, actions.last().action)
    }

    @Test
    fun aFoundFileIsNamedByItsLastPartUnderItsFolder() {
        val entry = SearchCatalog.file("/Users/a/docs/report.pdf", isDirectory = false)
        assertEquals("report.pdf", entry.item.title)
        assertEquals("/Users/a/docs", entry.item.subtitle)
        assertEquals(SearchAction.File("/Users/a/docs/report.pdf", false), entry.action)
    }
}
