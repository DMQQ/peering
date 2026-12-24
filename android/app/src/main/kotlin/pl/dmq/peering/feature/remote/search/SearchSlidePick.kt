package pl.dmq.peering.feature.remote.search

import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.input.pointer.AwaitPointerEventScope
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.PointerInputChange
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned

/** Press on a row, slide to another and lift to pick that one. A still tap is left to the row itself. */
internal class SearchSlidePick {
    var lit by mutableStateOf<String?>(null)
        private set
    private val rows = HashMap<String, Rect>()
    private var list: LayoutCoordinates? = null

    fun row(id: String): Modifier = Modifier.onGloballyPositioned { rows[id] = it.boundsInRoot() }

    /** [enabled] is false while the list scrolls, which needs the drag for itself. */
    fun list(shown: Set<String>, enabled: () -> Boolean, onSlide: () -> Unit, onPick: (String) -> Unit): Modifier = Modifier
        .onGloballyPositioned { list = it }
        .pointerInput(shown) {
            awaitEachGesture {
                val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                if (enabled()) follow(down, shown, onSlide, onPick)
                lit = null
            }
        }

    private suspend fun AwaitPointerEventScope.follow(
        down: PointerInputChange,
        shown: Set<String>,
        onSlide: () -> Unit,
        onPick: (String) -> Unit,
    ) {
        var sliding = false
        while (true) {
            val change = awaitPointerEvent(PointerEventPass.Initial).changes.firstOrNull { it.id == down.id } ?: return
            if (!sliding) sliding = (change.position - down.position).getDistance() > viewConfiguration.touchSlop
            if (sliding) {
                val under = rowAt(change.position, shown)
                if (under != null && under != lit) onSlide()
                lit = under
                change.consume()
            }
            if (!change.pressed) {
                if (sliding) lit?.let(onPick)
                return
            }
        }
    }

    private fun rowAt(position: Offset, shown: Set<String>): String? {
        val at = list?.takeIf { it.isAttached }?.localToRoot(position) ?: return null
        return shown.firstOrNull { rows[it]?.contains(at) == true }
    }
}
