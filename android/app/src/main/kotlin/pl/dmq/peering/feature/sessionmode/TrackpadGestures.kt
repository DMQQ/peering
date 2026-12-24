package pl.dmq.peering.feature.sessionmode

import kotlin.math.hypot
import pl.dmq.peering.session.screen.pointer.ScreenSize
import pl.dmq.peering.session.screen.pointer.TrackpadPad
import pl.dmq.peering.session.screen.viewport.ViewPoint

/**
 * Sits between the pad's fingers and the trackpad: turns each position by how the phone is held and notices a plain tap
 * for the ripple. Positions are dp. Not thread safe: events arrive in order from one thread.
 */
class TrackpadGestures(private val pad: TrackpadPad) {
    /** Called with where a plain one finger tap landed, unturned. */
    var onTapped: ((x: Double, y: Double) -> Unit)? = null
    var orientation = TrackpadOrientation(0)
    private val fingers = LinkedHashMap<Int, Pair<Double, Double>>()
    private var tapStart: Pair<Double, Double>? = null
    private var tapStartMs = 0L

    val fingerDown: Boolean get() = fingers.isNotEmpty()

    /** The first finger on the pad, unturned, for the dots to gather round. */
    val touch: Pair<Double, Double>? get() = fingers.values.firstOrNull()

    fun resize(width: Double, height: Double) {
        pad.size = ScreenSize(width, height)
    }

    fun holdRemaining(nowMs: Long): Long? = pad.touch.holdRemaining(nowMs)

    fun holdElapsed(nowMs: Long): Boolean = pad.touch.holdElapsed(nowMs)

    fun down(id: Int, x: Double, y: Double, timeMs: Long) {
        fingers[id] = x to y
        tapStart = if (fingers.size == 1) x to y else null
        tapStartMs = timeMs
        pad.touch.down(id, turned(x, y), timeMs)
    }

    fun move(moved: Map<Int, Pair<Double, Double>>) {
        val known = moved.filterKeys { it in fingers }
        fingers.putAll(known)
        pad.touch.move(known.mapValues { turned(it.value.first, it.value.second) })
    }

    fun up(id: Int, x: Double, y: Double, timeMs: Long) {
        if (fingers.remove(id) == null) return
        pad.touch.up(id, turned(x, y), timeMs)
        val start = tapStart
        if (fingers.isEmpty() && start != null && timeMs - tapStartMs <= TAP_MAX_MS && hypot(x - start.first, y - start.second) <= TAP_SLOP) {
            onTapped?.invoke(x, y)
        }
    }

    /** The pad went away or the system took the touch: no click, and a held drag lets go. */
    fun cancel() {
        fingers.clear()
        pad.touch.cancel()
    }

    private fun turned(x: Double, y: Double): ViewPoint = orientation.intended(x, y).let { ViewPoint(it.first, it.second) }

    private companion object {
        const val TAP_MAX_MS = 250L
        const val TAP_SLOP = 10.0
    }
}
