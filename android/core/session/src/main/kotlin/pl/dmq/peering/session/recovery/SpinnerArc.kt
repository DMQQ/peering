package pl.dmq.peering.session.recovery

import kotlin.math.PI
import kotlin.math.cos

/** The connecting arc's motion, read from the clock so two marks on screen, or one that replaces another, agree. */
object SpinnerArc {
    private const val TURN_MS = 1_150L
    private const val BREATH_MS = TURN_MS * 4 / 5
    private const val SHORTEST = 0.44

    fun turnDegrees(clockMs: Long): Double = (clockMs % TURN_MS) * 360.0 / TURN_MS

    /** The share of [length] drawn: the tail catches up with the head and falls behind again. */
    fun breath(clockMs: Long): Double {
        val eased = (1 - cos(PI * (clockMs % (BREATH_MS * 2)) / BREATH_MS)) / 2
        return SHORTEST + (1 - SHORTEST) * eased
    }

    /** The arc's length as a part of the circle for [fraction] of the way through the connection. */
    fun length(fraction: Double): Double = 0.12 + 0.38 * fraction
}
