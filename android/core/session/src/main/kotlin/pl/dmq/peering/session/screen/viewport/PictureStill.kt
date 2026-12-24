package pl.dmq.peering.session.screen.viewport

import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.sin
import kotlin.math.sqrt

/** The frozen picture that covers a switch of screen or window while the computer answers: where it is and where it goes. */
class PictureStill(private val from: PictureViewport, private val to: PictureViewport) {
    var viewport = from
        private set
    var hasArrived = from == to
        private set
    private var elapsed = 0.0

    internal fun step(seconds: Double) {
        if (hasArrived) return
        elapsed += seconds
        if (elapsed >= DURATION) {
            viewport = to
            hasArrived = true
            return
        }
        val progress = progress(elapsed)
        viewport = PictureViewport(
            between(from.zoom, to.zoom, progress),
            ViewSize(between(from.pan.width, to.pan.width, progress), between(from.pan.height, to.pan.height, progress)),
        )
    }

    private fun between(start: Double, end: Double, progress: Double) = start + (end - start) * progress

    companion object {
        private const val RESPONSE = 0.24
        private const val DAMPING = 0.84
        const val DURATION = RESPONSE * 1.6

        /** The underdamped spring's own solution, evaluated per frame. */
        fun progress(seconds: Double): Double {
            if (seconds <= 0) return 0.0
            val omega = 2 * PI / RESPONSE
            val damped = omega * sqrt(1 - DAMPING * DAMPING)
            val wave = cos(damped * seconds) + DAMPING * omega / damped * sin(damped * seconds)
            return 1 - exp(-DAMPING * omega * seconds) * wave
        }
    }
}
