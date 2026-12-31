package pl.dmq.peering.feature.onboarding

import androidx.compose.ui.Modifier
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = android.app.Application::class)
class TourProgressTest {
    @get:Rule val rule = createComposeRule()

    @Test
    fun `a screen reader is told which step of the tour is shown`() {
        rule.setContent { Progress(count = 6, index = 1, Modifier) }

        rule.onNodeWithContentDescription("Step 2 of 6").assertIsDisplayed()
    }
}
