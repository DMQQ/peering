package pl.dmq.peering.ui.kit

import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned

/** Where the controls a tour points at are, read from the views themselves. One that is gone or scrolled away has no entry. */
class TourAnchors {
    val rects = mutableStateMapOf<Any, Rect>()

    fun report(key: Any, rect: Rect) {
        if (rect.isEmpty) rects.remove(key) else rects[key] = rect
    }
}

val LocalTourAnchors = compositionLocalOf<TourAnchors?> { null }

@Composable
fun rememberTourAnchors(): TourAnchors = remember { TourAnchors() }

@Composable
fun Modifier.tourAnchor(key: Any, anchors: TourAnchors? = LocalTourAnchors.current): Modifier {
    if (anchors == null) return this
    DisposableEffect(anchors, key) { onDispose { anchors.rects.remove(key) } }
    return onGloballyPositioned { anchors.report(key, it.boundsInRoot()) }
}
