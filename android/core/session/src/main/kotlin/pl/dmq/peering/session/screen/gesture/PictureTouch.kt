package pl.dmq.peering.session.screen.gesture

import kotlin.math.hypot
import pl.dmq.peering.session.screen.viewport.ViewPoint
import pl.dmq.peering.session.screen.viewport.ViewSize

/**
 * Reads the fingers on the remote picture, one touch sequence at a time: from the first finger down to the last one up.
 * Positions are dp. Times come with each call, so nothing here reads a clock. Not thread safe.
 */
class PictureTouch(
    /** How long a still finger waits before it counts as held. */
    private val holdMillis: Long = HOLD_MS,
    /** Where nothing can be zoomed, two fingers only travel. */
    private val pinches: Boolean = true,
    private val heard: (TouchGesture) -> Unit,
) {
    /** While an arrangement of windows is shown a held finger lifts a tile instead of pressing the button. */
    var arranging = false

    private val fingers = LinkedHashMap<Int, ViewPoint>()
    private val pair = PairTracker(pinches, heard)
    private var first = 0
    private var origin = ViewPoint(0.0, 0.0)
    private var downAt = 0L
    private var mode = Mode.STILL
    private var peak = 0
    private var pairDone = false
    private var swipeTravel = ViewSize.ZERO

    companion object {
        const val HOLD_MS = 400L
        private const val SLOP = 10.0
        private const val LIFT_SLOP = 12.0
        private const val TWO_FINGER_TAP_MS = 250L
        private const val SWIPE_FINGERS = 3
        private const val SWIPE_MINIMUM = 40.0
    }

    private enum class Mode { STILL, DRAGGING, HOLDING, LIFTING, SPENT }

    fun down(id: Int, at: ViewPoint, timeMs: Long) {
        if (fingers.isEmpty()) start(id, at, timeMs)
        fingers[id] = at
        peak = maxOf(peak, fingers.size)
        when (fingers.size) {
            1 -> Unit
            2 -> {
                leaveOneFinger()
                val (a, b) = fingers.values.take(2)
                pair.begin(a, b)
                pairDone = false
            }
            else -> swipeBegins()
        }
    }

    fun move(id: Int, at: ViewPoint) = move(mapOf(id to at))

    /** Every finger that moved in one frame. Taken one at a time, two fingers travelling together read as a pinch. */
    fun move(moved: Map<Int, ViewPoint>) {
        val known = moved.filter { (id, at) -> fingers[id] != null && fingers[id] != at }
        if (known.isEmpty()) return
        val before = known.keys.associateWith { fingers.getValue(it) }
        fingers.putAll(known)
        when {
            peak >= SWIPE_FINGERS -> known.forEach { (id, at) -> swipeBy(before.getValue(id), at) }
            fingers.size == 2 && !pairDone -> fingers.values.toList().let { pair.move(it[0], it[1], SLOP) }
            fingers.size == 1 && first in known -> moveOne(before.getValue(first), known.getValue(first))
        }
    }

    private fun swipeBy(from: ViewPoint, to: ViewPoint) {
        swipeTravel = ViewSize(
            swipeTravel.width + (to.x - from.x) / fingers.size,
            swipeTravel.height + (to.y - from.y) / fingers.size,
        )
    }

    fun up(id: Int, at: ViewPoint, timeMs: Long) {
        if (id !in fingers) return
        move(id, at)
        if (peak == 2 && fingers.size == 2 && !pairDone) endPair(timeMs)
        fingers.remove(id)
        if (id == first) releaseFirst()
        if (fingers.isEmpty()) finish()
    }

    /** Drops every finger with no click, releasing whatever is held. */
    fun cancel() {
        if (mode == Mode.HOLDING) endHold() else leaveOneFinger()
        pair.end()
        fingers.clear()
        mode = Mode.SPENT
    }

    /** Milliseconds until the one finger down counts as held, or null when no hold is pending. */
    fun holdRemaining(nowMs: Long): Long? {
        if (mode != Mode.STILL || fingers.size != 1 || peak != 1) return null
        return (downAt + holdMillis - nowMs).coerceAtLeast(0)
    }

    /** True when the wait was over and the finger is now held. */
    fun holdElapsed(nowMs: Long): Boolean {
        if (holdRemaining(nowMs) != 0L) return false
        mode = if (arranging) Mode.LIFTING else Mode.HOLDING
        heard(if (arranging) TouchGesture.LiftStart(origin) else TouchGesture.HoldStart(origin))
        return true
    }

    private fun start(id: Int, at: ViewPoint, timeMs: Long) {
        first = id
        origin = at
        downAt = timeMs
        mode = Mode.STILL
        peak = 0
        swipeTravel = ViewSize.ZERO
    }

    private fun moveOne(previous: ViewPoint, at: ViewPoint) {
        val delta = ViewSize(at.x - previous.x, at.y - previous.y)
        when (mode) {
            Mode.STILL -> {
                val slop = if (arranging) LIFT_SLOP else SLOP
                if (hypot(at.x - origin.x, at.y - origin.y) <= slop) return
                mode = Mode.DRAGGING
                heard(TouchGesture.Stick(origin, at))
                heard(TouchGesture.Drag(ViewSize(at.x - origin.x, at.y - origin.y)))
            }
            Mode.DRAGGING -> {
                heard(TouchGesture.Stick(origin, at))
                heard(TouchGesture.Drag(delta))
            }
            Mode.HOLDING -> {
                heard(TouchGesture.Stick(origin, at))
                heard(TouchGesture.HoldMove(at, delta))
            }
            Mode.LIFTING -> heard(TouchGesture.LiftMove(at))
            Mode.SPENT -> Unit
        }
    }

    /** A second finger ends a drag; a held button stays down, so text can be selected and then scrolled to. */
    private fun leaveOneFinger() {
        when (mode) {
            Mode.DRAGGING -> heard(TouchGesture.Stick(origin, null))
            Mode.LIFTING -> heard(TouchGesture.LiftEnd)
            Mode.HOLDING -> return
            else -> Unit
        }
        mode = Mode.SPENT
    }

    private fun endPair(timeMs: Long) {
        if (!pair.hasMoved && mode != Mode.HOLDING && timeMs - downAt <= TWO_FINGER_TAP_MS) {
            heard(TouchGesture.SecondaryTap(origin))
        }
        pair.end()
        pairDone = true
    }

    private fun swipeBegins() {
        if (mode == Mode.HOLDING) endHold() else leaveOneFinger()
        mode = Mode.SPENT
        pair.end()
        pairDone = true
    }

    private fun releaseFirst() {
        when (mode) {
            Mode.STILL -> if (peak == 1) heard(TouchGesture.Tap(origin))
            Mode.DRAGGING -> heard(TouchGesture.Stick(origin, null))
            Mode.HOLDING -> endHold()
            Mode.LIFTING -> heard(TouchGesture.LiftEnd)
            Mode.SPENT -> Unit
        }
        mode = Mode.SPENT
    }

    private fun endHold() {
        heard(TouchGesture.Stick(origin, null))
        heard(TouchGesture.HoldEnd)
        mode = Mode.SPENT
    }

    private fun finish() {
        if (peak >= SWIPE_FINGERS && hypot(swipeTravel.width, swipeTravel.height) >= SWIPE_MINIMUM) {
            heard(TouchGesture.Swipe(swipeTravel))
        }
        peak = 0
    }
}
