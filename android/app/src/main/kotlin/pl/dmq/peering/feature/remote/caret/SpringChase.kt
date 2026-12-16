package pl.dmq.peering.feature.remote.caret

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.exp

/**
 * A value that chases a target as a critically damped spring would, and keeps its speed when the target moves. A picture
 * following a caret glides on through each keystroke instead of easing to a stop and starting again.
 */
internal class SpringChase(value: Double) {
    var value = value
        private set
    var velocity = 0.0
        private set

    /**
     * Advances by [seconds] toward [target]. The exact solution of the spring rather than a numeric step, so a long frame
     * cannot overshoot. [response] is the spring's period.
     */
    fun step(target: Double, seconds: Double, response: Double) {
        if (seconds <= 0 || response <= 0) return
        val omega = 2 * PI / response
        val offset = value - target
        val push = velocity + omega * offset
        val decay = exp(-omega * seconds)
        value = target + (offset + push * seconds) * decay
        velocity = (velocity - omega * push * seconds) * decay
    }

    /** Close enough to [target], and slow enough, that a jump to it cannot be seen. */
    fun hasSettled(target: Double, tolerance: Double): Boolean =
        abs(value - target) < tolerance && abs(velocity) < tolerance * SPEED_TOLERANCE_RATIO

    private companion object {
        const val SPEED_TOLERANCE_RATIO = 10
    }
}
