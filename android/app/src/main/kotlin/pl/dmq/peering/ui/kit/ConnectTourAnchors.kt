package pl.dmq.peering.ui.kit

import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned

/** Where the controls a tour points at are, read from the views themselves. One that is gone or scrolled away has no entry. */
class ConnectTourAnchors {
    val bounds = mutableStateMapOf<Any, Rect>()

    fun report(key: Any, rect: Rect) {
        if (rect.isEmpty) bounds.remove(key) else bounds[key] = rect
    }
}

@Composable
fun rememberConnectTourAnchors(): ConnectTourAnchors = remember { ConnectTourAnchors() }

fun Modifier.connectTourAnchor(anchors: ConnectTourAnchors, key: Any): Modifier = composed {
    DisposableEffect(anchors, key) { onDispose { anchors.bounds.remove(key) } }
    onGloballyPositioned { anchors.report(key, it.boundsInRoot()) }
}
