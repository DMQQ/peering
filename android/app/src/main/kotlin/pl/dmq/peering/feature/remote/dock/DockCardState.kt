package pl.dmq.peering.feature.remote.dock

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import pl.dmq.peering.session.screen.dock.AppActionKind

/** Which app's card is up, and which of its rows a sliding finger is over. Positions are in the root, in pixels. */
@Stable
class DockCardState {
    var shownApp by mutableStateOf<String?>(null)
        private set
    var anchorX by mutableStateOf(0f)
        private set
    var hovered by mutableStateOf<AppActionKind?>(null)
        private set
    private val rows = mutableMapOf<AppActionKind, Rect>()
    private var picked: ((AppActionKind) -> Unit)? = null

    fun show(app: String, anchor: Float) {
        shownApp = app
        anchorX = anchor
    }

    fun close() {
        shownApp = null
        hovered = null
        rows.clear()
    }

    fun offer(row: AppActionKind, bounds: Rect) {
        rows[row] = bounds
    }

    fun onPick(pick: (AppActionKind) -> Unit) {
        picked = pick
    }

    /** True when the finger has just come over another row. */
    fun slide(point: Offset): Boolean {
        val found = rows.entries.firstOrNull { it.value.contains(point) }?.key
        if (found == hovered) return false
        hovered = found
        return found != null
    }

    fun release() {
        val row = hovered
        hovered = null
        if (row != null) picked?.invoke(row)
    }
}
