package pl.dmq.peering.feature.agents

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect

/** Which row a sliding finger is over, so a list can light it and take it on release. Points and frames are in the window. */
internal class SlidePick {
    var hovered by mutableStateOf<String?>(null)
        private set

    private val frames = mutableMapOf<String, Rect>()
    private var start = Offset.Zero
    private var slop = 0f
    private var isSliding = false

    fun offer(id: String, frame: Rect) {
        frames[id] = frame
    }

    fun withdraw(id: String) {
        frames.remove(id)
    }

    /** A list may open under the finger, so until it has moved past [slop] the row it happens to be on is not one it chose. */
    fun begin(at: Offset, slop: Float) {
        start = at
        this.slop = slop
        isSliding = false
        hovered = null
    }

    fun slide(to: Offset) {
        if (!isSliding) isSliding = (to - start).getDistance() > slop
        if (isSliding) hovered = frames.entries.firstOrNull { it.value.contains(to) }?.key
    }

    /** The finger lifted: the row it was on, if any. */
    fun lift(): String? = hovered.also { hovered = null }

    /** The touch was taken away, so nothing is picked. */
    fun cancel() {
        hovered = null
    }
}
