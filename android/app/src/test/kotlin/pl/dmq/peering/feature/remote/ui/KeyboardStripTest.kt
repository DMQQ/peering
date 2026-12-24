package pl.dmq.peering.feature.remote.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import pl.dmq.peering.feature.remote.KeyboardBar
import pl.dmq.peering.feature.remote.KeyboardKeys
import pl.dmq.peering.feature.remote.ModifierLatch
import pl.dmq.peering.wire.Modifiers
import pl.dmq.peering.feature.remote.StickyModifier
import pl.dmq.peering.feature.remote.dictation.VoiceDictation

/** The card above the system keyboard, on a tablet in landscape. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = android.app.Application::class, qualifiers = "w1280dp-h800dp-land-xhdpi")
class KeyboardStripTest {
    @get:Rule val rule = createComposeRule()

    private val keys = mutableListOf<Pair<Int, Long>>()
    private val modifiers = mutableListOf<StickyModifier>()
    private var hidden = 0
    private var returns = 0

    private fun show(latches: Map<StickyModifier, ModifierLatch> = emptyMap()) {
        val dictation = VoiceDictation(ApplicationProvider.getApplicationContext(), hasMicrophone = { false }, askMicrophone = {})
        rule.setContent {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.BottomCenter) {
                KeyboardBar(
                    KeyboardKeys(
                        latches = latches,
                        onHide = { hidden++ },
                        onModifier = { modifiers += it },
                        onKey = { code, with -> keys += code to with },
                        onEnter = { returns++ },
                        dictation = dictation,
                        onDictated = {},
                    ),
                )
            }
        }
    }

    private fun press(text: String) = rule.onNodeWithText(text).performScrollTo().performClick()

    private fun pressNamed(name: String) = rule.onNodeWithContentDescription(name).performScrollTo().performClick()

    @Test
    fun `the row opens on the Mac's keys`() {
        show()

        listOf("esc", "⌘", "⇧", "⌥", "⌃", "home", "end", "pg up", "pg dn").forEach { rule.onNodeWithText(it).assertExists() }
        rule.onNodeWithText("Copy").assertDoesNotExist()
        rule.onNodeWithText("F1").assertDoesNotExist()
    }

    @Test
    fun `the switch key walks to shortcuts, then function keys, then back to keys`() {
        show()

        pressNamed("Shortcuts")
        rule.onNodeWithText("Copy").assertExists()
        rule.onNodeWithText("esc").assertDoesNotExist()

        pressNamed("Function keys")
        rule.onNodeWithText("F12").assertExists()
        rule.onNodeWithText("Copy").assertDoesNotExist()

        pressNamed("Keys")
        rule.onNodeWithText("esc").assertExists()
    }

    @Test
    fun `a function key sends its keycode with no modifiers`() {
        show()
        pressNamed("Shortcuts")
        pressNamed("Function keys")

        press("F5")

        assertEquals(listOf(96 to 0L), keys)
    }

    @Test
    fun `a shortcut sends its chord`() {
        show()
        pressNamed("Shortcuts")

        press("Redo")
        press("Copy")

        assertEquals(listOf(6 to (Modifiers.COMMAND or Modifiers.SHIFT), 8 to Modifiers.COMMAND), keys)
    }

    @Test
    fun `home and page down send the Mac's keycodes`() {
        show()

        press("home")
        press("pg dn")

        assertEquals(listOf(115 to 0L, 121 to 0L), keys)
    }

    @Test
    fun `a modifier key latches through the presenter and hide closes the keyboard`() {
        show()

        press("⌘")
        pressNamed("Hide keyboard")

        assertEquals(listOf(StickyModifier.COMMAND), modifiers)
        assertEquals(1, hidden)
    }

    @Test
    fun `a locked modifier carries a dot`() {
        show(latches = mapOf(StickyModifier.SHIFT to ModifierLatch.LOCKED))

        rule.onNodeWithText("⇧•").assertExists()
    }

    @Test
    fun `return stays in every mode and delete is left to the phone's keyboard`() {
        show()
        rule.onNodeWithContentDescription("Delete").assertDoesNotExist()
        pressNamed("Shortcuts")

        rule.onNodeWithContentDescription("Return").performClick()

        assertEquals(1, returns)
    }
}
