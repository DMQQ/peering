package pl.dmq.peering.feature.sessionmode

import android.os.SystemClock
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.PointerEvent
import androidx.compose.ui.input.pointer.changedToDown
import androidx.compose.ui.input.pointer.changedToUp
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChanged
import kotlinx.coroutines.withTimeoutOrNull

/** Feeds the fingers on a trackpad to [gestures] in dp; [onTouch] reports the first finger in pixels, for the dots. */
internal fun Modifier.padGestures(gestures: TrackpadGestures, onHeld: () -> Unit, onTouch: (Pair<Double, Double>?) -> Unit): Modifier =
    pointerInput(gestures) {
        try {
            awaitPointerEventScope {
                while (true) {
                    val waiting = gestures.holdRemaining(SystemClock.uptimeMillis())
                    val event = if (waiting == null) awaitPointerEvent() else withTimeoutOrNull(waiting) { awaitPointerEvent() }
                    if (event == null) {
                        if (gestures.holdElapsed(SystemClock.uptimeMillis())) onHeld()
                        continue
                    }
                    forward(gestures, event, density)
                    event.changes.forEach { it.consume() }
                    onTouch(gestures.touch?.let { it.first * density to it.second * density })
                }
            }
        } finally {
            // A gesture that ends with fingers still recorded was cancelled or taken by a parent: let go.
            if (gestures.fingerDown) gestures.cancel()
            onTouch(null)
        }
    }

private fun forward(gestures: TrackpadGestures, event: PointerEvent, density: Float) {
    val moved = LinkedHashMap<Int, Pair<Double, Double>>()
    event.changes.forEach { change ->
        val id = change.id.value.toInt()
        val x = (change.position.x / density).toDouble()
        val y = (change.position.y / density).toDouble()
        when {
            change.changedToDown() -> gestures.down(id, x, y, change.uptimeMillis)
            change.changedToUp() -> gestures.up(id, x, y, change.uptimeMillis)
            change.positionChanged() -> moved[id] = x to y
        }
    }
    if (moved.isNotEmpty()) gestures.move(moved)
}
