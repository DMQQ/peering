package pl.dmq.peering.session.screen.viewport

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.exp

/** A value that chases a target as a critically damped spring would, and keeps its speed when the target moves. */
class SpringChase(value: Double) {
    var value = value
        private set
    var velocity = 0.0
        private set

    /** The spring's exact solution, so a long frame cannot overshoot. [response] is the spring's period in seconds. */
    fun step(target: Double, seconds: Double, response: Double) {
        if (seconds <= 0 || response <= 0) return
        val omega = 2 * PI / response
        val offset = value - target
        val push = velocity + omega * offset
        val decay = exp(-omega * seconds)
        value = target + (offset + push * seconds) * decay
        velocity = (velocity - omega * push * seconds) * decay
    }

    /** Sets the value outright and stops: a finger or a hard reset takes the value over from the spring. */
    fun jump(to: Double) {
        value = to
        velocity = 0.0
    }

    /** Close enough to [target], and slow enough, that a jump to it cannot be seen. */
    fun hasSettled(target: Double, tolerance: Double): Boolean =
        abs(value - target) < tolerance && abs(velocity) < tolerance * SPEED_TOLERANCE_RATIO

    private companion object {
        const val SPEED_TOLERANCE_RATIO = 10
    }
}
