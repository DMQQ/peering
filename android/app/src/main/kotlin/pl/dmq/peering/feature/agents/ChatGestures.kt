package pl.dmq.peering.feature.agents

import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.calculateZoom
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.unit.dp
import kotlin.math.abs

private const val PINCHED = 0.75f

/** Pinching the chat in opens the tab grid, as pinching a page in does in a browser. Watched first, taken by no one. */
internal fun Modifier.pinchesOut(action: () -> Unit): Modifier = composed {
    val current by rememberUpdatedState(action)
    pointerInput(Unit) {
        awaitEachGesture {
            awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
            var zoom = 1f
            do {
                val event = awaitPointerEvent(PointerEventPass.Initial)
                zoom *= event.calculateZoom()
            } while (event.changes.any { it.pressed })
            if (zoom < PINCHED) current()
        }
    }
}

/** A swipe up on the tray opens the tab grid, where a browser's toolbar opens its tabs. */
internal fun Modifier.swipesUp(action: () -> Unit): Modifier = composed {
    val current by rememberUpdatedState(action)
    pointerInput(Unit) {
        awaitEachGesture {
            val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
            var last = down.position
            do {
                val event = awaitPointerEvent(PointerEventPass.Initial)
                event.changes.firstOrNull { it.id == down.id }?.let { last = it.position }
            } while (event.changes.any { it.pressed })
            val moved = last - down.position
            if (moved.y < -70.dp.toPx() && abs(moved.x) < 50.dp.toPx()) current()
        }
    }
}
