package pl.dmq.peering.feature.remote

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import pl.dmq.peering.R
import pl.dmq.peering.session.screen.pointer.ScreenSize
import pl.dmq.peering.session.screen.pointer.StickPolicy
import pl.dmq.peering.session.screen.pointer.StickZone
import pl.dmq.peering.session.screen.viewport.ViewSize
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/** The controls that come and go with a finger on the picture: the drag pill, and sideways the mouse beside the stick. */
@Composable
internal fun PointerControlsLayer(
    canvas: RemoteCanvasPresenter,
    state: CanvasUiState,
    canvasSize: ViewSize,
    stickShown: Boolean,
    sideways: Boolean,
    modifier: Modifier = Modifier,
) {
    StickLinger(canvas, state)
    Box(modifier.fillMaxSize()) {
        if (state.dragging) DragPill(Modifier.align(Alignment.TopCenter).padding(top = ChromeMetrics.edgeInset + 6.dp))
        val stick = state.stick
        if (stick != null && stickShown && sideways) {
            val size = ScreenSize(StickMouseSize.width.value.toDouble(), StickMouseSize.height.value.toDouble())
            val centre = StickZone.clickButtons(stick.origin, ScreenSize(canvasSize.width, canvasSize.height), size)
            StickMouse(
                canvas::stickButton,
                canvas::stickScroll,
                Modifier.offset(centre.x.dp - StickMouseSize.width / 2, centre.y.dp - StickMouseSize.height / 2),
            )
        }
    }
}

/** The stick leaves a few seconds after its finger, unless a button beside it is used or held. */
@Composable
private fun StickLinger(canvas: RemoteCanvasPresenter, state: CanvasUiState) {
    LaunchedEffect(state.stick, state.clicks, state.stickScrolls, state.buttonsHeld) {
        if (state.stick?.isHeld != false || state.buttonsHeld) return@LaunchedEffect
        delay(StickPolicy.LINGER_MILLIS)
        canvas.dropStick()
    }
}

@Composable
private fun DragPill(modifier: Modifier) {
    Row(
        modifier.height(34.dp).background(PeeringColors.accent, PillShape).padding(horizontal = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(SessionIcons.holding, contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(16.dp))
        Text(stringResource(R.string.session_dragging), style = PeeringText.captionSemibold, color = PeeringColors.ink, modifier = Modifier.padding(start = 6.dp))
    }
}
