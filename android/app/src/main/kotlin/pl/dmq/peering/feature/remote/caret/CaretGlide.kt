package pl.dmq.peering.feature.remote.caret

import pl.dmq.peering.feature.remote.CanvasViewport

/**
 * The picture's way to where following the caret wants it: a spring each for the zoom and the two directions of the pan.
 * A new target is taken up mid-glide with the speed already gathered, so typing reads as one movement; started afresh
 * for every caret, the picture stepped along in small separate moves.
 */
internal class CaretGlide(from: CanvasViewport) {
    class Step(val viewport: CanvasViewport, val settled: Boolean)

    private val zoom = SpringChase(from.zoom)
    private val across = SpringChase(from.panX)
    private val down = SpringChase(from.panY)

    /** Advances by [seconds] toward [target]: the viewport to draw, which is the target itself once the glide rests on it. */
    fun step(target: CanvasViewport, seconds: Double): Step {
        zoom.step(target.zoom, seconds, RESPONSE_SECONDS)
        across.step(target.panX, seconds, RESPONSE_SECONDS)
        down.step(target.panY, seconds, RESPONSE_SECONDS)
        val settled = zoom.hasSettled(target.zoom, ZOOM_TOLERANCE) &&
            across.hasSettled(target.panX, PAN_TOLERANCE) &&
            down.hasSettled(target.panY, PAN_TOLERANCE)
        return if (settled) Step(target, true) else Step(CanvasViewport(zoom.value, across.value, down.value), false)
    }

    private companion object {
        /**
         * The springs' period. Typing recorded in Chrome and TextEdit at 0.42 made the glide's speed rise and fall by a
         * third with each keystroke; at 0.6 by a quarter, while a jump across the screen still arrives in about a quarter second.
         */
        const val RESPONSE_SECONDS = 0.6
        const val ZOOM_TOLERANCE = 0.001
        const val PAN_TOLERANCE = 0.25
    }
}
