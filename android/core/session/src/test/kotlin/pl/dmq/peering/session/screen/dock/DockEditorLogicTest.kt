package pl.dmq.peering.session.screen.dock

import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.wire.Modifiers
import org.junit.Assert.assertEquals
import org.junit.Test

class DockEditorLogicTest {
    private class MapStore : KeyValueStore {
        val values = mutableMapOf<String, String>()
        override fun read(key: String): String? = values[key]
        override fun write(key: String, value: String) {
            values[key] = value
        }
    }

    private val store = MapStore()

    @Test
    fun `an edit is published at once and read back by the next launch`() {
        val layouts = DockLayoutStore(store)

        layouts.change { it.withShown(false, "files") }

        assertEquals(setOf("files"), layouts.layout.value.hidden)
        assertEquals(setOf("files"), DockLayoutStore(store).layout.value.hidden)
    }

    @Test
    fun `reset goes back to a fresh layout for good`() {
        val layouts = DockLayoutStore(store)
        layouts.change { it.reordered(listOf("files", "apps")).copy(showsAppActions = false) }

        layouts.reset()

        assertEquals(DockLayout(), layouts.layout.value)
        assertEquals(DockLayout(), DockLayoutStore(store).layout.value)
    }

    @Test
    fun `the buttons are named as the phone names them, tools first`() {
        assertEquals(
            listOf(
                "sources", "keys", "trackpad", "clipboard", "files", "shortcuts",
                "escape", "tab", "enter", "delete", "missionControl", "left", "up", "down", "right",
            ),
            DockButton.ids,
        )
    }

    @Test
    fun `a chord lists control, option, shift and command before the key`() {
        val all = Modifiers(Modifiers.COMMAND or Modifiers.SHIFT or Modifiers.OPTION or Modifiers.CONTROL)

        assertEquals("⌃⌥⇧⌘A", DockKey.chord(0, all))
        assertEquals("⌘↩", DockKey.chord(36, Modifiers(Modifiers.COMMAND)))
        assertEquals("?", DockKey.chord(200, Modifiers(0)))
    }

    @Test
    fun `the key list has the named keys then letters, digits and symbols`() {
        val names = DockKey.all.map { it.name }

        assertEquals(listOf("↩", "⇥", "␣", "⌫", "esc"), names.take(5))
        assertEquals("abcdefghijklmnopqrstuvwxyz0123456789-=[];',./`\\".uppercase().map(Char::toString), names.takeLast(47))
        assertEquals(DockKey.all.size, DockKey.all.map { it.keyCode }.toSet().size)
        assertEquals("A", DockKey.all.first { it.keyCode == DockKey.DEFAULT_KEY_CODE }.name)
    }

    @Test
    fun `apps are listed once, by name, ignoring case and accents`() {
        fun app(id: String, title: String) = DockLayout.PinnedApp(id, title)
        val apps = listOf(app("z", "zed"), app("e", "Éditeur"), app("z", "Zed again"), app("a", "Arc"))

        assertEquals(listOf("Arc", "Éditeur", "zed"), DockAppChoices.of(apps, "").map { it.title })
        assertEquals(listOf("Éditeur"), DockAppChoices.of(apps, "edit").map { it.title })
    }

    @Test
    fun `moving an item keeps the others in order`() {
        assertEquals(listOf("b", "c", "a", "d"), listOf("a", "b", "c", "d").moved(0, 2))
        assertEquals(listOf("d", "a", "b", "c"), listOf("a", "b", "c", "d").moved(3, 0))
        assertEquals(listOf("a", "b"), listOf("a", "b").moved(5, 0))
    }

    @Test
    fun `a dragged row lands on the nearest slot and never outside the list`() {
        assertEquals(1, dragTarget(from = 1, rows = 0.4f, count = 4))
        assertEquals(3, dragTarget(from = 1, rows = 1.6f, count = 4))
        assertEquals(3, dragTarget(from = 1, rows = 9f, count = 4))
        assertEquals(0, dragTarget(from = 1, rows = -9f, count = 4))
    }
}
