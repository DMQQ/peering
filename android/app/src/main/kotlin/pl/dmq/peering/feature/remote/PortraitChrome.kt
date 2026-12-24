package pl.dmq.peering.feature.remote

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.HorizontalDivider
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.feature.remote.caret.FollowCursorButton
import pl.dmq.peering.feature.remote.caret.reportsChromeDock
import pl.dmq.peering.feature.remote.caret.reportsTypingKeyboardBar
import pl.dmq.peering.feature.remote.caret.reportsTypingPanel
import pl.dmq.peering.feature.remote.dock.DockCardState
import pl.dmq.peering.feature.remote.dock.DockWindowsHost
import pl.dmq.peering.feature.remote.dock.LocalDockApps
import pl.dmq.peering.session.screen.dock.DockLayout
import pl.dmq.peering.session.screen.dock.DockStrip
import pl.dmq.peering.ui.kit.blockTouches
import pl.dmq.peering.ui.kit.tourAnchor
import pl.dmq.peering.session.screen.tour.TourTarget
import pl.dmq.peering.ui.theme.DockCollapsedShape
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.TrayShape

/**
 * The portrait arrangement: the status bar across the top and, across the bottom, the dock with the open panel above it as
 * one surface. With the keyboard up both give way to the keyboard bar.
 */
@Composable
internal fun PortraitChrome(
    state: ChromeState,
    handlers: ChromeHandlers,
    card: DockCardState,
    panel: @Composable (SessionPanel) -> Unit,
    modifier: Modifier = Modifier,
) {
    LaunchedEffect(state.openPanel, state.keyboardShown) { card.close() }
    BoxWithConstraints(modifier.fillMaxSize()) {
        val panelHeight = (maxHeight - PANEL_HEADROOM).coerceAtLeast(MIN_PANEL_HEIGHT)
        val apps = LocalDockApps.current
        val layout = LocalDockLayout.current?.layout?.collectAsState()?.value ?: DockLayout()
        val columns = DockStrip.columns(maxWidth.value.toDouble())
        val pins = state.hostId?.let(layout::pins).orEmpty()
        val sheets = DockSheet.of(apps?.pages(columns, pins).orEmpty(), layout, state.profile, columns, state.oneWindow, state.macHost)
        // The zoom step points at the wheel, which upright is otherwise out only with the stick.
        if (state.wheelShown || LocalTourTarget.current == TourTarget.SCROLL) {
            ScrollWheel(
                onNotch = handlers.onNotch,
                label = stringResource(R.string.session_scroll_computer),
                modifier = Modifier.align(Alignment.BottomStart).padding(start = ChromeMetrics.edgeInset, bottom = DOCK_CLEARANCE).tourAnchor(TourTarget.SCROLL),
            )
        }
        Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally) {
            Box(Modifier.weight(1f))
            if (state.keyboardShown) {
                FollowCursorButton(Modifier.align(Alignment.End))
                KeyboardBar(handlers.keyboardKeys, Modifier.padding(horizontal = ChromeMetrics.edgeInset).reportsTypingKeyboardBar())
            } else {
                val shape = if (state.openPanel != null) TrayShape else DockCollapsedShape
                Column(Modifier.dockWidth().clip(shape).background(PeeringColors.containerHigh).blockTouches()) {
                    FloatingPanel(state.openPanel, panelHeight, Modifier.reportsTypingPanel(), connected = true, onClose = handlers.onClosePanel, content = panel)
                    if (state.openPanel != null) HorizontalDivider(color = PeeringColors.ink.copy(alpha = 0.12f))
                    SessionDock(
                        sheets = sheets,
                        apps = apps,
                        card = card,
                        control = { button, modifier -> DockControlButton(button, state, handlers, modifier) },
                        onChord = handlers.onChord,
                        modifier = Modifier.reportsChromeDock().tourAnchor(TourTarget.DOCK),
                    )
                }
            }
        }
        DockWindowsHost(apps, sheets.flatMap { it.apps }, card, bottom = DOCK_CLEARANCE)
    }
}

/** What the status bar and the dock leave a panel. */
private val PANEL_HEADROOM: Dp = 138.dp
private val MIN_PANEL_HEIGHT: Dp = 140.dp
private val DOCK_CLEARANCE: Dp = ChromeMetrics.dockHeight + ChromeMetrics.panelGap
