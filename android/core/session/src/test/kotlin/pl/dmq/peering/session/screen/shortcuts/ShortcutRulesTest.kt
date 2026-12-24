package pl.dmq.peering.session.screen.shortcuts

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.wire.CaptureSourceKind
import pl.dmq.peering.wire.FrontmostApp

class ShortcutRulesTest {
    private val frontmost = FrontmostApp("Safari", "com.apple.Safari", "Start Page")

    private fun watched(kind: CaptureSourceKind, title: String = "Xcode", subtitle: String? = null) =
        SuggestionContext.Watched(kind, title, subtitle, "com.apple.dt.Xcode")

    @Test
    fun `every combo key has its own keycode, the Mac's`() {
        assertEquals(ComboKeys.all.size, ComboKeys.all.map { it.keyCode }.toSet().size)
        assertEquals(21, ComboKeys.all.first { it.label == "4" }.keyCode)
        assertEquals(8, ComboKeys.all.first { it.label == "C" }.keyCode)
        assertEquals(49, ComboKeys.all.first { it.label == "space" }.keyCode)
    }

    @Test
    fun `a tap latches a modifier and a second tap releases it`() {
        assertFalse(ModifierHoldRule.releasesOnLift(wasLatchedAtPress = false, keysPressedWhileHeld = false))
        assertTrue(ModifierHoldRule.releasesOnLift(wasLatchedAtPress = true, keysPressedWhileHeld = false))
    }

    @Test
    fun `a held modifier lets go with the finger unless it was latched beforehand`() {
        assertTrue(ModifierHoldRule.releasesOnLift(wasLatchedAtPress = false, keysPressedWhileHeld = true))
        assertFalse(ModifierHoldRule.releasesOnLift(wasLatchedAtPress = true, keysPressedWhileHeld = true))
    }

    @Test
    fun `a watched window or application wins over the frontmost app`() {
        val window = SuggestionContext.choose(watched(CaptureSourceKind.WINDOW, "Peering.xcodeproj", "Xcode"), frontmost, isTyping = false)
        val application = SuggestionContext.choose(watched(CaptureSourceKind.APPLICATION), frontmost, isTyping = true)

        assertEquals(SuggestionContext("Xcode", "com.apple.dt.Xcode", false), window)
        assertEquals(SuggestionContext("Xcode", "com.apple.dt.Xcode", true), application)
    }

    @Test
    fun `a display falls back to the frontmost app, by bundle id when it has no name`() {
        val display = watched(CaptureSourceKind.DISPLAY, "Built-in")
        val bare = FrontmostApp(bundleIdentifier = "com.example.Tool")

        assertEquals("Safari", SuggestionContext.choose(display, frontmost, false)?.applicationName)
        assertEquals("com.example.Tool", SuggestionContext.choose(null, bare, false)?.applicationName)
        assertNull(SuggestionContext.choose(display, null, false))
        assertNull(SuggestionContext.choose(null, FrontmostApp(), false))
    }

    @Test
    fun `the app's own shortcuts lead, then the general ones, six in all`() {
        val ids = ShortcutSuggestions.ids(listOf("a.1", "a.2", "a.3", "a.4", "a.5"), isTyping = false)

        assertEquals(listOf("a.1", "a.2", "a.3", "a.4", "general.find", "general.newtab"), ids)
    }

    @Test
    fun `typing in an unknown app starts with paste`() {
        assertEquals("general.paste", ShortcutSuggestions.ids(emptyList(), isTyping = true).first())
        assertEquals("general.find", ShortcutSuggestions.ids(emptyList(), isTyping = false).first())
    }

    @Test
    fun `suggested keys lead the row and the same keystroke is not listed twice`() {
        val suggested = listOf("app.paste" to 9, "app.run" to 15)
        val general = listOf("copy" to 8, "paste" to 9, "find" to 3)

        val ordered = ShortcutSuggestions.ordered(suggested, general) { it.second }

        assertEquals(listOf("app.paste", "app.run", "copy", "find"), ordered.map { it.first })
    }
}
