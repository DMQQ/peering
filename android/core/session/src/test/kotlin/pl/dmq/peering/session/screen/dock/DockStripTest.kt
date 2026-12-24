package pl.dmq.peering.session.screen.dock

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test
import pl.dmq.peering.wire.Modifiers

class DockStripTest {
    private fun ids(items: List<DockItem<String>>) = items.map {
        when (it) {
            is DockItem.Button -> it.button.id
            is DockItem.Custom -> it.shortcut.label
            is DockItem.AppAction -> it.action
        }
    }

    @Test
    fun `a phone has five columns and a wide screen one per sixty`() {
        assertEquals(5, DockStrip.columns(360.0))
        assertEquals(10, DockStrip.columns(640.0))
        assertEquals(15, DockStrip.columns(2000.0))
    }

    @Test
    fun `the apps page holds at least four apps`() {
        assertEquals(4, DockStrip.appsPerPage(5))
        assertEquals(8, DockStrip.appsPerPage(10))
    }

    @Test
    fun `mission control needs a mac showing its whole screen`() {
        assertFalse(DockButton.MISSION_CONTROL in DockStrip.hidden(oneWindow = false, macHost = true, hasAppsPage = false))
        assertEquals(setOf(DockButton.MISSION_CONTROL), DockStrip.hidden(oneWindow = true, macHost = true, hasAppsPage = false))
        assertEquals(setOf(DockButton.MISSION_CONTROL), DockStrip.hidden(oneWindow = false, macHost = false, hasAppsPage = false))
    }

    @Test
    fun `an application's shortcuts follow the tools that are shown`() {
        val hidden = DockStrip.hidden(oneWindow = false, macHost = true, hasAppsPage = true)
        val items = DockStrip.items(DockLayout(), hidden, listOf("Run"))

        assertEquals(listOf("trackpad", "clipboard", "files", "shortcuts", "Run", "escape"), ids(items).take(6))
    }

    @Test
    fun `the person's order and their own shortcuts are kept`() {
        val (layout, id) = DockLayout().adding("Mine", 1, Modifiers(Modifiers.COMMAND))
        val items = DockStrip.items<String>(layout.reordered(listOf(id, "escape")), emptySet(), emptyList())

        assertEquals(listOf("Mine", "escape", "sources"), ids(items).take(3))
    }

    @Test
    fun `a layout that turned application shortcuts off shows none`() {
        val items = DockStrip.items(DockLayout(showsAppActions = false), emptySet(), listOf("Run"))

        assertFalse("Run" in ids(items))
    }

    @Test
    fun `a running app can be brought up and quit, a stopped one only opened`() {
        assertEquals(
            listOf(AppActionKind.BRING_UP, AppActionKind.OPEN, AppActionKind.NEW_WINDOW, AppActionKind.CLOSE_WINDOWS, AppActionKind.QUIT),
            AppActionKind.offered(isRunning = true, hasWindows = true, raises = true, quits = true),
        )
        assertEquals(
            listOf(AppActionKind.OPEN, AppActionKind.NEW_WINDOW),
            AppActionKind.offered(isRunning = false, hasWindows = false, raises = true, quits = true),
        )
    }
}
