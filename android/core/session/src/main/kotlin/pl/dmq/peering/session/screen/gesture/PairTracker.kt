package pl.dmq.peering.session.screen.gesture

import kotlin.math.abs
import kotlin.math.hypot
import pl.dmq.peering.session.screen.viewport.ViewPoint
import pl.dmq.peering.session.screen.viewport.ViewSize

/** Two fingers from one frame to the next: whether they travel together or pinch. */
internal class PairTracker(private val pinches: Boolean, private val heard: (TouchGesture) -> Unit) {
    var isPinching = false
        private set
    private var isDragging = false
    private var startSpread = 0.0
    private var lastSpread = 0.0
    private var start = ViewPoint(0.0, 0.0)
    private var last = ViewPoint(0.0, 0.0)

    /** True once the pair has done something, so lifting it is not a tap. */
    val hasMoved: Boolean get() = isPinching || isDragging

    fun begin(first: ViewPoint, second: ViewPoint) {
        isPinching = false
        isDragging = false
        start = middle(first, second)
        last = start
        startSpread = spread(first, second)
        lastSpread = startSpread
    }

    fun move(first: ViewPoint, second: ViewPoint, slop: Double) {
        val centre = middle(first, second)
        val apart = spread(first, second)
        if (pinches && !isPinching && startSpread > 0 && abs(apart / startSpread - 1) > PINCH_THRESHOLD && abs(apart - startSpread) > slop / 2) {
            isPinching = true
            lastSpread = startSpread
        }
        val drift = ViewSize(centre.x - last.x, centre.y - last.y)
        if (isPinching) {
            if (lastSpread > 0) heard(TouchGesture.Pinch(apart / lastSpread, centre, drift))
        } else if (isDragging) {
            heard(TouchGesture.PairDrag(drift))
        } else if (hypot(centre.x - start.x, centre.y - start.y) > slop) {
            isDragging = true
            heard(TouchGesture.PairStart(start))
            heard(TouchGesture.PairDrag(ViewSize(centre.x - start.x, centre.y - start.y)))
        }
        last = centre
        lastSpread = apart
    }

    fun end() {
        if (isPinching) heard(TouchGesture.PinchEnd)
        isPinching = false
        isDragging = false
    }

    private fun middle(a: ViewPoint, b: ViewPoint) = ViewPoint((a.x + b.x) / 2, (a.y + b.y) / 2)

    private fun spread(a: ViewPoint, b: ViewPoint) = hypot(a.x - b.x, a.y - b.y)

    private companion object {
        const val PINCH_THRESHOLD = 0.05
    }
}
