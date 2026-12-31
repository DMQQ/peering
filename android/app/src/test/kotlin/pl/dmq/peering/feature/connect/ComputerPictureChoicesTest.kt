package pl.dmq.peering.feature.connect

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.assertIsSelected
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
import pl.dmq.peering.session.hosts.ComputerFrame
import pl.dmq.peering.session.hosts.HostPicture

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = android.app.Application::class)
class ComputerPictureChoicesTest {
    @get:Rule val rule = createComposeRule()

    private var picture by mutableStateOf(HostPicture(model = "iMac19,1"))

    private fun show() = rule.setContent {
        Column(Modifier.verticalScroll(rememberScrollState())) {
            ComputerPictureChoices("studio", picture) { picture = picture.picking(it) }
        }
    }

    @Test
    fun aPickReplacesTheReportedComputerUntilAutomaticIsTurnedOnAgain() {
        show()
        rule.onNodeWithText("Automatic").assertIsOn()
        rule.onNodeWithText("iMac").assertIsSelected()

        rule.onNodeWithText("Windows PC").performScrollTo().performClick()
        assertEquals(ComputerFrame.WindowsPc, picture.picked)
        rule.onNodeWithText("Automatic").assertIsOff()

        rule.onNodeWithText("Automatic").performScrollTo().performClick()
        assertEquals(null, picture.picked)
        rule.onNodeWithText("iMac").assertIsSelected()
    }

    /** Turning the switch off has to leave the same computer on the card. */
    @Test
    fun turningAutomaticOffKeepsTheComputerShown() {
        show()
        rule.onNodeWithText("Automatic").performClick()
        assertEquals(ComputerFrame.IMac, picture.picked)
    }
}
