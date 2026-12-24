package pl.dmq.peering.feature.remote

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.statusBars
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import pl.dmq.peering.feature.remote.caret.TypingArea
import pl.dmq.peering.session.screen.WindowBarRules
import pl.dmq.peering.session.screen.ZoomPillRules
import pl.dmq.peering.session.screen.viewport.ViewRect
import pl.dmq.peering.wire.CaptureSource
import pl.dmq.peering.wire.PerformWindowAction
import pl.dmq.peering.wire.SetCaptureSource
import pl.dmq.peering.wire.WindowAction

/** The window bar standing on a cast window. [modifier] must place it in the canvas's own coordinates. */
@Composable
internal fun WindowControlsLayer(
    model: RemoteModel,
    state: RemoteUiState,
    canvas: CanvasUiState,
    presenter: RemoteCanvasPresenter,
    area: TypingArea,
    modifier: Modifier = Modifier,
) {
    val cast = WindowBarRules.cast(state.chosenSource, state.pictureIdentity?.sourceId, state.catalog)
        ?.takeIf { state.hostName != null && !state.showsMosaic } ?: return
    val shown = canvas.shown ?: return
    val window = ViewRect(shown.left, shown.top, shown.width, shown.height)
    val spot = WindowBarRules.place(window, presenter.picture.canvas, canvas.zoom, safeTop(area)) ?: return
    val display = state.catalog?.displays?.firstOrNull()?.source
    Box(modifier.fillMaxSize()) {
        WindowControlBar(
            appName = cast.name,
            maxNameWidth = spot.nameWidth,
            onBack = display?.let { { model.commands.send(SetCaptureSource(it)) } },
            onClose = cast.closeWindowId?.let { id -> { model.commands.send(PerformWindowAction(id, WindowAction.CLOSE)) } },
            modifier = Modifier.offset(spot.left.dp, spot.top.dp),
        )
    }
}

/** The zoom pill over the chrome. [modifier] must place it in the canvas's own coordinates. */
@Composable
internal fun ZoomPillLayer(
    canvas: CanvasUiState,
    presenter: RemoteCanvasPresenter,
    screen: SessionScreenState,
    area: TypingArea,
    pillExpanded: Boolean,
    mosaic: Boolean,
    landscape: Boolean,
    modifier: Modifier = Modifier,
) {
    val scale = LocalDensity.current.density.toDouble()
    val statusBottom = area.inCanvas(area.status, scale)?.bottom.takeUnless { landscape || screen.immersive }
    val barTop = area.inCanvas(area.keyboardBar, scale)?.top?.takeIf { screen.keyboardShown && it > 0 }
    val shown = ZoomPillRules.shown(
        canvas.magnification,
        mosaic,
        panelInTheWay = screen.openPanel != null && screen.openPanel != SessionPanel.TRACKPAD,
        pillExpanded = pillExpanded,
        holdDragging = canvas.holdDragging,
    )
    ZoomPill(shown, canvas.magnification, ZoomPillRules.top(statusBottom, safeTop(area), barTop), presenter::fitToCanvas, modifier)
}

/** How far the status bar reaches into the canvas, which the cutout padding may already have moved below it. */
@Composable
private fun safeTop(area: TypingArea): Double {
    val density = LocalDensity.current
    val inset = WindowInsets.statusBars.getTop(density)
    return ((inset - (area.canvas?.top ?: 0f)) / density.density).toDouble().coerceAtLeast(0.0)
}
