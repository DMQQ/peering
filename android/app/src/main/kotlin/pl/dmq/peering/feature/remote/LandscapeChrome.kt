package pl.dmq.peering.feature.remote

import androidx.compose.animation.core.animateDpAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.feature.remote.caret.FollowCursorButton
import pl.dmq.peering.feature.remote.caret.reportsTypingKeyboardBar
import pl.dmq.peering.session.screen.dock.DockButton
import pl.dmq.peering.session.screen.tour.TourTarget
import pl.dmq.peering.ui.kit.tourAnchor

/**
 * The landscape arrangement: the wheel under one rail of controls at the right edge, which slides away while the stick is
 * dragged, and the panel over the middle. The status capsule and the apps at the left are drawn with the status layer.
 */
@Composable
internal fun LandscapeChrome(
    state: ChromeState,
    handlers: ChromeHandlers,
    panel: @Composable (SessionPanel) -> Unit,
    modifier: Modifier = Modifier,
) {
    BoxWithConstraints(modifier.fillMaxSize()) {
        val railHeight = (maxHeight - ChromeMetrics.edgeInset * 3 - WHEEL_HEIGHT).coerceAtLeast(MIN_RAIL)
        val aside by animateDpAsState(if (state.stickShown) ASIDE else 0.dp, label = "rail aside")
        Column(
            Modifier.align(Alignment.TopEnd).offset(x = aside).padding(top = ChromeMetrics.edgeInset, end = ChromeMetrics.edgeInset),
            verticalArrangement = Arrangement.spacedBy(ChromeMetrics.panelGap),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            CompositionLocalProvider(LocalRailMetrics provides RailMetrics.roomy) {
                ControlRail(railHeight, Modifier.tourAnchor(TourTarget.RAIL)) { RailButtons(state, handlers) }
            }
            if (!state.keyboardShown && !state.mosaic) {
                ScrollWheel(handlers.onNotch, stringResource(R.string.session_scroll_computer), Modifier.tourAnchor(TourTarget.SCROLL), height = WHEEL_HEIGHT)
            }
        }
        val panelHeight = (maxHeight - PANEL_HEADROOM).coerceAtLeast(MIN_RAIL)
        Column(Modifier.align(Alignment.BottomCenter).padding(bottom = if (state.keyboardShown) 0.dp else ChromeMetrics.edgeInset)) {
            FloatingPanel(state.openPanel, panelHeight, onClose = handlers.onClosePanel, content = panel)
            if (state.keyboardShown) {
                FollowCursorButton(Modifier.align(Alignment.End))
                KeyboardBar(handlers.keyboardKeys, Modifier.padding(horizontal = ChromeMetrics.edgeInset).reportsTypingKeyboardBar(), landscape = true)
            }
        }
    }
}

@Composable
private fun RailButtons(state: ChromeState, handlers: ChromeHandlers) {
    DockControlButton(DockButton.SOURCES, state, handlers)
    DockControlButton(DockButton.KEYS, state, handlers)
    AppKeys(state, handlers)
    DockControlButton(DockButton.SHORTCUTS, state, handlers)
    DockControlButton(DockButton.CLIPBOARD, state, handlers)
    QuickActions.of(windows = !state.macHost).forEach { action ->
        ChordRailButton(action.chord, action.label, { handlers.onChord(action) })
    }
    listOf(
        DockButton.ESCAPE, DockButton.TAB, DockButton.UP, DockButton.DOWN, DockButton.LEFT, DockButton.RIGHT,
        DockButton.DELETE, DockButton.FILES,
    ).forEach { DockControlButton(it, state, handlers) }
}

private val WHEEL_HEIGHT: Dp = 112.dp
private val MIN_RAIL: Dp = 140.dp
private val PANEL_HEADROOM: Dp = 60.dp
private val ASIDE: Dp = 174.dp
