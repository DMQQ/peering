package pl.dmq.peering.feature.remote

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import pl.dmq.peering.feature.remote.caret.FollowCursorButton
import pl.dmq.peering.feature.remote.caret.reportsTypingKeyboardBar

/**
 * The landscape arrangement: a rail down each side, the status bar between them, and the panel over the middle.
 */
@Composable
internal fun LandscapeChrome(
    state: ChromeState,
    handlers: ChromeHandlers,
    panel: @Composable (SessionPanel) -> Unit,
    modifier: Modifier = Modifier,
) {
    BoxWithConstraints(modifier.fillMaxSize()) {
        val railHeight = (maxHeight - ChromeMetrics.bottomInset - ChromeMetrics.edgeInset * 2).coerceAtLeast(MIN_RAIL)
        Row(
            Modifier.fillMaxSize().padding(start = ChromeMetrics.edgeInset, end = ChromeMetrics.edgeInset, top = ChromeMetrics.edgeInset),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.Top,
        ) {
            ControlRail(Modifier.heightIn(max = railHeight)) {
                listOf(DockControl.KEYS, DockControl.SHORTCUTS, DockControl.CLIPBOARD, DockControl.SOURCES, DockControl.SETTINGS)
                    .forEach { DockControlButton(it, state, handlers) }
            }
            ControlRail(Modifier.heightIn(max = railHeight)) {
                QuickActions.defaults.forEach { action -> ChordRailButton(action.chord, action.label, { handlers.onChord(action) }) }
                listOf(DockControl.ESCAPE, DockControl.TAB, DockControl.UP, DockControl.DOWN, DockControl.LEFT, DockControl.RIGHT, DockControl.DELETE)
                    .forEach { DockControlButton(it, state, handlers) }
            }
        }
        val panelHeight = (maxHeight - STATUS_BAR - ChromeMetrics.edgeInset * 2).coerceAtLeast(MIN_RAIL)
        Column(Modifier.align(Alignment.BottomCenter).padding(bottom = if (state.keyboardShown) 0.dp else ChromeMetrics.bottomInset)) {
            FloatingPanel(state.openPanel, panelHeight, Modifier, panel)
            if (state.keyboardShown) {
                FollowCursorButton(Modifier.align(Alignment.End))
                KeyboardBar(handlers.keyboardKeys, Modifier.padding(horizontal = ChromeMetrics.edgeInset).reportsTypingKeyboardBar(), landscape = true)
            }
        }
    }
}

private val MIN_RAIL: Dp = 140.dp
private val STATUS_BAR: Dp = 44.dp
