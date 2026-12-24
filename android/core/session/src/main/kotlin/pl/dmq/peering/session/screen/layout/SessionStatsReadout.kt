package pl.dmq.peering.session.screen.layout

import java.math.BigDecimal
import java.math.RoundingMode
import kotlin.math.roundToLong

/** The figures the session pill can show on request: the round trip, the frame rate and the received bitrate. */
object SessionStatsReadout {
    /** Null when nothing is asked for, or nothing asked for has been measured yet. */
    fun line(
        showsPing: Boolean,
        showsVideo: Boolean,
        latencyMilliseconds: Double?,
        framesPerSecond: Double,
        kilobitsPerSecond: Double,
    ): String? {
        val parts = mutableListOf<String>()
        if (showsPing && latencyMilliseconds != null && latencyMilliseconds.isFinite() && latencyMilliseconds >= 0) {
            parts += "${latencyMilliseconds.roundToLong()} ms"
        }
        if (showsVideo) {
            parts += "${maxOf(0.0, framesPerSecond).roundToLong()} fps"
            parts += bitrate(kilobitsPerSecond)
        }
        return parts.takeIf { it.isNotEmpty() }?.joinToString(" · ")
    }

    /** Kilobits under one megabit, megabits with one decimal above it, rounded half to even as iOS does. */
    private fun bitrate(kilobitsPerSecond: Double): String {
        val kbps = maxOf(0.0, kilobitsPerSecond)
        if (kbps < 1000) return "${kbps.roundToLong()} kbps"
        return BigDecimal(kbps / 1000).setScale(1, RoundingMode.HALF_EVEN).toPlainString() + " Mbps"
    }
}
