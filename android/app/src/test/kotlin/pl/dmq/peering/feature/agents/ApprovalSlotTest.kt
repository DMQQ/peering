package pl.dmq.peering.feature.agents

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Text
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import pl.dmq.peering.session.agent.PendingApproval
import pl.dmq.peering.wire.AgentToolCall

/** Where a chat shows what its agent is waiting on. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = android.app.Application::class, qualifiers = "w852dp-h393dp-land-xxhdpi")
class ApprovalSlotTest {
    @get:Rule val rule = createAndroidComposeRule<androidx.activity.ComponentActivity>()

    private val port = FakeAgentsPort()
    private var ask by mutableStateOf<PendingApproval?>(null)

    private fun showChat(detail: String = "rm -rf build") {
        ask = PendingApproval("A1", AgentToolCall(id = "c1", name = "Bash", title = "Run command", detail = detail), reason = null)
        rule.setContent {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.BottomCenter) {
                ApprovalSlot(port, "S1", ask, onDismiss = { ask = null }) { Text("composer") }
            }
        }
    }

    @Test
    fun `on its side the request takes the composer's place and leaves the chat above it`() {
        showChat(detail = "make clean && ".repeat(80))

        rule.onNodeWithText("composer").assertDoesNotExist()
        rule.onNodeWithText("Deny").assertIsDisplayed()
        assertTrue(rule.onNodeWithContentDescription("Close").getUnclippedBoundsInRoot().top > 180.dp)
    }

    @Test
    fun `allowing from the card answers the agent`() {
        showChat()

        rule.onNodeWithText("Allow").performClick()

        assertEquals(listOf("approve:S1:A1:Allow"), port.calls)
    }

    @Test
    fun `back puts the request aside unanswered and brings the composer back`() {
        showChat()

        rule.runOnUiThread { rule.activity.onBackPressedDispatcher.onBackPressed() }

        rule.onNodeWithText("composer").assertIsDisplayed()
        rule.onNodeWithText("Allow").assertDoesNotExist()
        assertEquals(emptyList<String>(), port.calls)
    }

    @Test
    @Config(qualifiers = "w393dp-h852dp-port-xxhdpi")
    fun `held upright the request opens over the chat and the composer stays`() {
        showChat()

        rule.onNodeWithText("composer").assertExists()
        rule.onNodeWithText("Allow").assertExists()
    }
}
