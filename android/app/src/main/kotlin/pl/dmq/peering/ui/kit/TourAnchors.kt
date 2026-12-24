package pl.dmq.peering.ui.kit

import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import pl.dmq.peering.session.screen.tour.TourTarget

/** Where the controls a tour describes are, read from the views so a step for one that is not there is dropped. */
class TourAnchors {
    val rects = mutableStateMapOf<TourTarget, Rect>()
}

val LocalTourAnchors = compositionLocalOf<TourAnchors?> { null }

@Composable
fun Modifier.tourAnchor(target: TourTarget): Modifier {
    val anchors = LocalTourAnchors.current ?: return this
    DisposableEffect(anchors, target) { onDispose { anchors.rects.remove(target) } }
    return onGloballyPositioned { anchors.rects[target] = it.boundsInRoot() }
}
