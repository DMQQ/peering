package pl.dmq.peering.session.recovery

import kotlin.math.exp

/**
 * How far along a connection looks, from the four steps it has: reaching, securing, waiting for the picture, arrived.
 * Each step sets a floor, and a pending step creeps toward a ceiling short of the next one.
 */
object ConnectProgress {
    private val floors = doubleArrayOf(0.08, 0.38, 0.68, 1.0)
    private const val CREEP_SHARE = 0.7
    private const val CREEP_SECONDS = 1.5

    fun fraction(stage: Int, secondsInStage: Double): Double {
        val step = stage.coerceIn(0, floors.lastIndex)
        if (step == floors.lastIndex) return 1.0
        val floor = floors[step]
        val ceiling = floor + CREEP_SHARE * (floors[step + 1] - floor)
        return floor + (ceiling - floor) * (1 - exp(-secondsInStage.coerceAtLeast(0.0) / CREEP_SECONDS))
    }
}
