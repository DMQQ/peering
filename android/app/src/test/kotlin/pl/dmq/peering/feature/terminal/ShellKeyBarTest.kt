package pl.dmq.peering.feature.terminal

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import pl.dmq.peering.session.terminal.ShellTyping

/** The row over the soft keyboard, and the one Arrows key that stands in for four. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = android.app.Application::class, qualifiers = "w393dp-h852dp-port-xxhdpi")
class ShellKeyBarTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    private val sent = mutableListOf<String>()

    @Before
    fun showBar() {
        rule.setContent {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.BottomCenter) {
                ShellKeyBar(ShellTyping(send = { sent += it }, submitted = {}, preferSmallText = {}), onDone = {})
            }
        }
    }

    private fun key(name: String): SemanticsNodeInteraction = rule.onNodeWithContentDescription(name)

    @Test
    fun `the pad opens from one key, stays up while it is used and shuts from the same key`() {
        key("Up arrow").assertDoesNotExist()

        key("Arrows").performClick()
        repeat(2) { key("Up arrow").performTouchInput { down(center); up() } }
        key("Left arrow").performTouchInput { down(center); up() }
        assertEquals(listOf("\u001B[A", "\u001B[A", "\u001B[D"), sent)

        key("Arrows").performClick()
        key("Up arrow").assertDoesNotExist()
    }

    @Test
    fun `a held arrow repeats until it is let go`() {
        key("Arrows").performClick()

        key("Down arrow").performTouchInput { down(center) }
        rule.mainClock.advanceTimeBy(700)
        key("Down arrow").performTouchInput { up() }
        val whileHeld = sent.size
        rule.mainClock.advanceTimeBy(700)

        assertEquals("pressed once, then every 80 ms from 450 ms on", 5, whileHeld)
        assertEquals(whileHeld, sent.size)
        assertEquals(setOf("\u001B[B"), sent.toSet())
    }

    @Test
    fun `back shuts the pad before it leaves the shell`() {
        key("Arrows").performClick()

        rule.runOnIdle { rule.activity.onBackPressedDispatcher.onBackPressed() }

        key("Up arrow").assertDoesNotExist()
        assertEquals(false, rule.activity.isFinishing)
    }
}
