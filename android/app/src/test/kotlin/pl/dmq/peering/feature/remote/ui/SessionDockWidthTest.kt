package pl.dmq.peering.feature.remote.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Text
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onAllNodesWithText
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import pl.dmq.peering.feature.remote.DockControl
import pl.dmq.peering.feature.remote.SessionDock
import pl.dmq.peering.feature.remote.dockWidth

/** The dock the session draws along the bottom, at a phone's width and at a tablet's. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = android.app.Application::class)
class SessionDockWidthTest {
    @get:Rule val rule = createComposeRule()

    private fun showDock() {
        rule.setContent {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.BottomCenter) {
                SessionDock(
                    profile = null,
                    control = { control, modifier -> Text(control.name, modifier) },
                    onChord = {},
                    modifier = Modifier.dockWidth().testTag("dock"),
                )
            }
        }
    }

    /** Buttons wholly inside the dock: the next page's first button peeks in at the edge and is not counted. */
    private fun shownControls(): Int {
        val dock = rule.onNodeWithTag("dock").fetchSemanticsNode().boundsInRoot
        return DockControl.entries.count { control ->
            rule.onAllNodesWithText(control.name).fetchSemanticsNodes().any { node ->
                val box = node.boundsInRoot
                box.left >= dock.left && box.right <= dock.right && box.width >= node.size.width - 1
            }
        }
    }

    @Test
    @Config(qualifiers = "w393dp-h852dp-xxhdpi")
    fun `a phone dock shows five buttons on its first page`() {
        showDock()

        assertEquals(5, shownControls())
    }

    @Test
    @Config(qualifiers = "w1280dp-h800dp-land-xhdpi")
    fun `a tablet dock shows nine buttons on its first page, as the iPad dock does`() {
        showDock()

        assertEquals(9, shownControls())
    }
}
