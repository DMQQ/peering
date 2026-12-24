package pl.dmq.peering.feature.remote

import android.os.SystemClock
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.PointerEvent
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.PointerType
import androidx.compose.ui.input.pointer.changedToDown
import androidx.compose.ui.input.pointer.changedToUp
import androidx.compose.ui.input.pointer.isSecondaryPressed
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChanged
import kotlinx.coroutines.withTimeoutOrNull
import pl.dmq.peering.session.screen.viewport.ViewPoint

/** How far one detent of a mouse wheel moves, in dp. */
private const val MOUSE_NOTCH_DP = 24.0

/** Feeds fingers and a physical mouse on the picture to [presenter], in dp. A cancelled touch releases what is held. */
internal fun Modifier.pictureGestures(presenter: RemoteCanvasPresenter, onHeld: () -> Unit): Modifier = pointerInput(presenter) {
    try {
        awaitPointerEventScope {
            while (true) {
                val waiting = presenter.holdRemaining(SystemClock.uptimeMillis())
                val event = if (waiting == null) awaitPointerEvent() else withTimeoutOrNull(waiting) { awaitPointerEvent() }
                if (event == null) {
                    if (presenter.onHoldElapsed(SystemClock.uptimeMillis())) onHeld()
                    continue
                }
                if (!forwardMouse(presenter, event, density)) forwardTouches(presenter, event, density)
                event.changes.forEach { it.consume() }
            }
        }
    } finally {
        presenter.cancelPointers()
    }
}

/** True when the event was a mouse's and has been dealt with: a mouse hovers, scrolls and right clicks, but never drags the pointer. */
private fun forwardMouse(presenter: RemoteCanvasPresenter, event: PointerEvent, density: Float): Boolean {
    val change = event.changes.firstOrNull()?.takeIf { it.type == PointerType.Mouse } ?: return false
    val x = (change.position.x / density).toDouble()
    val y = (change.position.y / density).toDouble()
    return when {
        event.type == PointerEventType.Scroll -> {
            val delta = change.scrollDelta
            presenter.onPointerScroll(-delta.x * MOUSE_NOTCH_DP, -delta.y * MOUSE_NOTCH_DP)
            true
        }
        event.type == PointerEventType.Press && event.buttons.isSecondaryPressed -> {
            presenter.onSecondaryButton(x, y)
            true
        }
        event.type == PointerEventType.Move && !change.pressed -> {
            presenter.onHover(x, y)
            true
        }
        else -> false
    }
}

private fun forwardTouches(presenter: RemoteCanvasPresenter, event: PointerEvent, density: Float) {
    val moved = LinkedHashMap<Int, ViewPoint>()
    event.changes.forEach { change ->
        val id = change.id.value.toInt()
        val at = ViewPoint((change.position.x / density).toDouble(), (change.position.y / density).toDouble())
        when {
            change.changedToDown() -> presenter.onPointerDown(id, at.x, at.y, change.uptimeMillis)
            change.changedToUp() -> presenter.onPointerUp(id, at.x, at.y, change.uptimeMillis)
            change.positionChanged() -> moved[id] = at
        }
    }
    if (moved.isNotEmpty()) presenter.onPointersMoved(moved)
}
