package pl.dmq.peering.feature.remote.ui

import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Text
import androidx.compose.runtime.remember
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
import pl.dmq.peering.feature.remote.DockSheet
import pl.dmq.peering.feature.remote.dock.DockCardState
import pl.dmq.peering.session.screen.dock.DockButton
import pl.dmq.peering.session.screen.dock.DockLayout
import pl.dmq.peering.session.screen.dock.DockStrip
import pl.dmq.peering.feature.remote.SessionDock
import pl.dmq.peering.feature.remote.dockWidth

/** The dock the session draws along the bottom, at a phone's width and at a tablet's. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = android.app.Application::class)
class SessionDockWidthTest {
    @get:Rule val rule = createComposeRule()

    private fun showDock() {
        rule.setContent {
            BoxWithConstraints(Modifier.fillMaxSize(), contentAlignment = Alignment.BottomCenter) {
                SessionDock(
                    sheets = DockSheet.of(emptyList(), DockLayout(), null, DockStrip.columns(maxWidth.value.toDouble()), oneWindow = false, macHost = true),
                    apps = null,
                    card = remember { DockCardState() },
                    control = { button, modifier -> Text(button.name, modifier) },
                    onChord = { it.toString() },
                    modifier = Modifier.dockWidth().testTag("dock"),
                )
            }
        }
    }

    /** Buttons wholly inside the dock: the next page is off to the side and not counted. */
    private fun shownControls(): Int {
        val dock = rule.onNodeWithTag("dock").fetchSemanticsNode().boundsInRoot
        return DockButton.entries.count { control ->
            rule.onAllNodesWithText(control.name).fetchSemanticsNodes().any { node ->
                val box = node.boundsInRoot
                box.left >= dock.left && box.right <= dock.right && box.width >= node.size.width - 1
            }
        }
    }

    @Test
    @Config(qualifiers = "w393dp-h852dp-xxhdpi")
    fun `a phone dock shows six buttons on its first page`() {
        showDock()

        assertEquals(6, shownControls())
    }

    @Test
    @Config(qualifiers = "w600dp-h960dp-xhdpi")
    fun `a small tablet's dock spreads the controls over two even pages`() {
        showDock()

        assertEquals(6, shownControls())
    }

    @Test
    @Config(qualifiers = "w800dp-h1280dp-xhdpi")
    fun `a tablet dock holds every control on one page`() {
        showDock()

        assertEquals(12, shownControls())
    }
}
