package pl.dmq.peering.feature.remote

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.wire.Modifiers

class KeyStripTest {
    @Test
    fun `the switch key walks keys, shortcuts, function keys and back`() {
        assertEquals(KeyStripMode.SHORTCUTS, KeyStripMode.KEYS.next)
        assertEquals(KeyStripMode.FUNCTION_KEYS, KeyStripMode.SHORTCUTS.next)
        assertEquals(KeyStripMode.KEYS, KeyStripMode.FUNCTION_KEYS.next)
    }

    @Test
    fun `the shortcuts are the iPhone's eleven general ones in its order`() {
        assertEquals(
            listOf("copy", "paste", "cut", "undo", "redo", "selectall", "save", "find", "newtab", "reopentab", "reload"),
            KeyStrip.shortcuts.map { it.id },
        )
    }

    @Test
    fun `redo and reopen tab add shift to command`() {
        val both = Modifiers.COMMAND or Modifiers.SHIFT

        assertEquals(both, KeyStrip.shortcuts.first { it.id == "redo" }.modifiers)
        assertEquals(both, KeyStrip.shortcuts.first { it.id == "reopentab" }.modifiers)
        assertTrue(KeyStrip.shortcuts.filter { it.id !in setOf("redo", "reopentab") }.all { it.modifiers == Modifiers.COMMAND })
    }

    @Test
    fun `navigation keys carry the Mac's home end and page keycodes`() {
        assertEquals(listOf(115, 119, 116, 121), KeyStrip.navigation.map { it.keyCode })
    }
}
