package pl.dmq.peering.feature.remote

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import pl.dmq.peering.session.screen.pointer.StickPolicy
import pl.dmq.peering.session.screen.tour.ScreenHints
import pl.dmq.peering.session.screen.tour.TourTarget
import pl.dmq.peering.ui.kit.tourAnchor

/** Null where nothing remembers, which shows neither the hint nor the tour. */
internal val LocalScreenHints = compositionLocalOf<ScreenHints?> { null }

/** The step on screen, so a control that is only sometimes out can come out for it. */
internal val LocalTourTarget = compositionLocalOf<TourTarget?> { null }

/** The picture the first step rings, and the place in its lower half where a drag would leave the stick. */
@Composable
internal fun PictureTourAnchors(canvas: CanvasUiState, frame: Modifier) {
    val shown = canvas.shown ?: return
    Box(frame) {
        Box(
            Modifier.offset(shown.left.dp, shown.top.dp).size(shown.width.dp, shown.height.dp).tourAnchor(TourTarget.PICTURE),
        )
        val diameter = StickPolicy.DIAMETER.dp
        Box(
            Modifier
                .offset((shown.left + shown.width / 2).dp - diameter / 2, (shown.top + shown.height * 0.7).dp - diameter / 2)
                .size(diameter)
                .tourAnchor(TourTarget.STICK),
        )
    }
}
