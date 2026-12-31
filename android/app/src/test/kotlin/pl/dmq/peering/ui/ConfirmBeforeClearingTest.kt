package pl.dmq.peering.ui

import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import pl.dmq.peering.feature.settings.LogActions
import pl.dmq.peering.feature.settings.LogRows
import pl.dmq.peering.feature.settings.dock.DockEditorScreen
import pl.dmq.peering.feature.terminal.LaunchHistoryHeading
import pl.dmq.peering.session.screen.dock.DockLayout

/** What one tap used to empty for good is asked about first. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = android.app.Application::class, qualifiers = "w393dp-h852dp-port-xxhdpi")
class ConfirmBeforeClearingTest {
    @get:Rule val rule = createComposeRule()

    private var done = 0

    private fun asksThenDoes(button: String, question: String, confirm: String) {
        rule.onNodeWithText(button).performClick()
        rule.onNodeWithText("Cancel").performClick()
        assertEquals("cancelled", 0, done)
        rule.onNodeWithText(question).assertDoesNotExist()

        rule.onNodeWithText(button).performClick()
        rule.onNodeWithText(question).assertIsDisplayed()
        rule.onNodeWithText(confirm).performClick()
        assertEquals("confirmed", 1, done)
        rule.onNodeWithText(question).assertDoesNotExist()
    }

    @Test
    fun `clearing the logs`() {
        rule.setContent { LogRows(LogActions(export = { true }, clear = { done++; true }), header = { "" }) }

        asksThenDoes("Clear logs", "Clear the logs?", "Clear")
        rule.onNodeWithText("Cleared").assertIsDisplayed()
    }

    @Test
    fun `clearing the terminal history`() {
        rule.setContent { LaunchHistoryHeading(onClear = { done++ }) }

        asksThenDoes("Clear history", "Clear the terminal history?", "Clear")
    }

    @Test
    fun `resetting the dock`() {
        val changed = DockLayout(showsAppActions = false)
        rule.setContent {
            DockEditorScreen(changed, hostId = null, onChange = { edit -> if (edit(changed) == DockLayout()) done++ }, onChooseApps = {}, onBack = {})
        }
        rule.onNodeWithText("Reset dock").performScrollTo()

        asksThenDoes("Reset dock", "Reset the dock?", "Reset")
    }
}
