package pl.dmq.peering.feature.agents

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** The + of the Agents page and the list it opens. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = android.app.Application::class, qualifiers = "w393dp-h852dp-port-xxhdpi")
class AgentPickerTest {
    @get:Rule val rule = createComposeRule()

    private val picked = mutableListOf<String>()
    private var isOpen by mutableStateOf(false)

    private fun showPage() {
        val agents = AgentCatalog.options(listOf("claude", "codex", "opencode"))
        rule.setContent {
            val board = androidx.compose.runtime.remember { SlidePick() }
            Box(Modifier.fillMaxSize()) {
                HubAddButton(picksOnHold = true, board, onOpen = { isOpen = true }, onPick = { picked += it }, Modifier.align(Alignment.BottomEnd))
                AgentPicker(isOpen, agents, emptyList(), board, onChoose = { picked += it }, onDismiss = { isOpen = false })
            }
        }
    }

    private fun add() = rule.onNodeWithContentDescription("New chat")

    private fun row(name: String): SemanticsNodeInteraction = rule.onNode(hasText(name) and hasClickAction())

    private fun centre(node: SemanticsNodeInteraction): Offset = node.fetchSemanticsNode().boundsInRoot.center

    @Test
    fun `a finger slid over the list takes the agent it lifts on`() {
        showPage()
        add().performClick()

        val target = centre(row("Claude Code")) - row("OpenCode").fetchSemanticsNode().positionInRoot
        row("OpenCode").performTouchInput {
            down(center)
            moveTo(center - Offset(0f, 60f))
            moveTo(target)
            up()
        }

        assertEquals(listOf("claude"), picked)
    }

    @Test
    fun `a hold on the button opens the list and the same finger picks from it`() {
        showPage()

        add().performTouchInput { down(center) }
        rule.mainClock.advanceTimeBy(1_000)
        rule.waitForIdle()
        val target = centre(row("Codex")) - add().fetchSemanticsNode().positionInRoot
        add().performTouchInput {
            moveTo(target)
            up()
        }

        assertEquals(listOf("codex"), picked)
    }

    @Test
    fun `a hold that does not move leaves the list open with nothing picked`() {
        showPage()

        add().performTouchInput { down(center) }
        rule.mainClock.advanceTimeBy(1_000)
        add().performTouchInput { up() }

        row("Codex").assertIsDisplayed()
        assertEquals(emptyList<String>(), picked)
    }

    @Test
    @Config(qualifiers = "w568dp-h200dp-land-xxhdpi")
    fun `where the list scrolls a slide moves it and picks nothing`() {
        showPage()
        add().performClick()

        row("OpenCode").performTouchInput {
            down(center)
            moveBy(Offset(0f, 90f))
            moveBy(Offset(0f, 90f))
            up()
        }

        assertEquals(emptyList<String>(), picked)
    }
}
