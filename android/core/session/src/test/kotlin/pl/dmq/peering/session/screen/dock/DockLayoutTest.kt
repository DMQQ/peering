package pl.dmq.peering.session.screen.dock

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.wire.Modifiers

class DockLayoutTest {
    private val offered = listOf("sources", "keys", "trackpad", "escape")
    private val command = Modifiers(Modifiers.COMMAND)

    @Test
    fun `an untouched layout keeps the default order`() {
        assertEquals(offered, DockLayout().arranged(offered))
    }

    @Test
    fun `moves persist and hidden buttons are left out`() {
        val layout = DockLayout()
            .reordered(listOf("escape", "sources", "keys", "trackpad"))
            .withShown(false, "keys")
        assertEquals(listOf("escape", "sources", "trackpad"), layout.arranged(offered))
        assertEquals(listOf("escape", "sources", "keys", "trackpad"), layout.ordered(offered))
        assertEquals(listOf("escape", "sources", "keys", "trackpad"), layout.withShown(true, "keys").arranged(offered))
    }

    @Test
    fun `a button added by a later build appears at the end`() {
        val layout = DockLayout().reordered(listOf("escape", "sources"))
        assertEquals(listOf("escape", "sources", "files"), layout.arranged(listOf("sources", "escape", "files")))
    }

    @Test
    fun `a custom shortcut is offered, and removing it forgets it`() {
        val chord = Modifiers(Modifiers.COMMAND or Modifiers.SHIFT)
        val (added, id) = DockLayout().adding("Shot", 21, chord)
        assertTrue(id.startsWith("custom:"))
        assertEquals(offered + id, added.arranged(offered))
        assertEquals(chord, added.shortcut(id)?.modifiers)
        val removed = added.withShown(false, id).removingShortcut(id)
        assertEquals(offered, removed.arranged(offered))
        assertTrue(removed.hidden.isEmpty())
    }

    @Test
    fun `pins are per computer, and unpinning the last returns to automatic`() {
        val safari = DockLayout.PinnedApp("com.apple.Safari", "Safari")
        val pinned = DockLayout().togglingPin(safari, "a")
        assertEquals(listOf(safari), pinned.pins("a"))
        assertTrue(pinned.pins("b").isEmpty())
        assertEquals(DockLayout(), pinned.togglingPin(safari, "a"))
        assertEquals(DockLayout(), pinned.withPins(emptyList(), "a"))
    }

    @Test
    fun `survives a round trip through its stored text, and unreadable text is a fresh layout`() {
        val layout = DockLayout(showsAppActions = false)
            .adding("A", 0, command).first
            .togglingPin(DockLayout.PinnedApp("b", "B"), "host")
        assertEquals(layout, DockLayout.fromStored(layout.stored))
        assertEquals(DockLayout(), DockLayout.fromStored("nonsense"))
        assertEquals(DockLayout(), DockLayout.fromStored(null))
        assertTrue(DockLayout().showsAppActions)
    }
}
