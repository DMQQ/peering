package pl.dmq.peering.feature.remote

import kotlin.math.abs
import kotlin.math.hypot

/** Follows two or more fingers from one frame to the next: whether they pinch, and how far they moved and spread. */
internal class PinchTracker {
    class Frame(val centroid: CanvasPoint, val spread: Double)

    /** What the fingers did since the last frame: [dx] and [dy] are the centroid's move, [zoomFactor] the spread ratio. */
    class Movement(val pinching: Boolean, val zoomFactor: Double, val dx: Double, val dy: Double)

    var pinching = false
        private set
    private var startSpread = 0.0
    private var lastSpread = 0.0
    private var lastCentroid = CanvasPoint(0.0, 0.0)

    fun stop() {
        pinching = false
    }

    /** Mean distance from the centroid, so the spread ratio between two frames is the zoom factor. */
    fun frameOf(points: Collection<CanvasPoint>): Frame? {
        val count = points.size.toDouble()
        val centroid = CanvasPoint(points.sumOf { it.x } / count, points.sumOf { it.y } / count)
        val spread = points.sumOf { hypot(it.x - centroid.x, it.y - centroid.y) } / count
        return if (spread > 0) Frame(centroid, spread) else null
    }

    fun advance(frame: Frame): Movement {
        if (!pinching && abs(frame.spread / startSpread - 1) > PINCH_THRESHOLD) pinching = true
        val move = Movement(pinching, frame.spread / lastSpread, frame.centroid.x - lastCentroid.x, frame.centroid.y - lastCentroid.y)
        lastSpread = frame.spread
        lastCentroid = frame.centroid
        return move
    }

    /** Starts a new pinch baseline whenever the set of touching fingers changes. */
    fun rebaseline(points: Collection<CanvasPoint>) {
        pinching = false
        if (points.size < 2) return
        val frame = frameOf(points) ?: return
        startSpread = frame.spread
        lastSpread = frame.spread
        lastCentroid = frame.centroid
    }

    private companion object {
        const val PINCH_THRESHOLD = 0.05
    }
}
