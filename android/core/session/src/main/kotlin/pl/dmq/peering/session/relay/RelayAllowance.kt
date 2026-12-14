package pl.dmq.peering.session.relay

import kotlin.math.floor

/** A stretch of relayed time, in unix seconds. */
data class RelaySpan(val startSeconds: Double, val endSeconds: Double) {
    fun overlapWith(fromSeconds: Double, toSeconds: Double): Double =
        (minOf(endSeconds, toSeconds) - maxOf(startSeconds, fromSeconds)).coerceAtLeast(0.0)
}

/** What the relay said was left in the day's window. It is the relay's own counter, so it outranks the phone's sum of session clocks. */
data class RelayRemainingReport(val seconds: Double, val receivedAtSeconds: Double)

/** The relay's allowance window: one day of unix time, so the meter and the server's counter turn over together. */
object RelayAllowance {
    const val WINDOW_SECONDS = 24 * 3_600.0

    fun windowNumber(atSeconds: Double): Double = floor(atSeconds / WINDOW_SECONDS)

    /**
     * The figure to show. The relay's number is a baseline taken at one moment, so only relayed time after it comes off. Null
     * when the plan is unmetered ([allowanceSeconds] null) or when the relay has not spoken this window, which leaves the
     * phone's own sum to answer.
     */
    fun secondsRemaining(allowanceSeconds: Double?, report: RelayRemainingReport?, liveRelaySpans: List<RelaySpan>, nowSeconds: Double): Double? {
        if (allowanceSeconds == null) return null
        if (report == null || windowNumber(report.receivedAtSeconds) != windowNumber(nowSeconds)) return null
        // A spent allowance stays spent for its window.
        if (report.seconds == 0.0) return 0.0
        if (nowSeconds <= report.receivedAtSeconds) return report.seconds
        val spent = liveRelaySpans.sumOf { it.overlapWith(report.receivedAtSeconds, nowSeconds) }
        return maxOf(0.0, report.seconds - spent)
    }
}

/** When the app asks the relay what is left, and about which host. */
object RelayRemainingAskPolicy {
    const val MINIMUM_INTERVAL_SECONDS = 60.0

    /** Never while a relayed session is live: the session's own answer would race this one, and the estimate already subtracts its time. */
    fun shouldAsk(
        isMetered: Boolean,
        hasIdentity: Boolean,
        hostId: String?,
        relayedSessionLive: Boolean,
        lastAskedAtSeconds: Double?,
        nowSeconds: Double,
    ): Boolean {
        if (!isMetered || !hasIdentity || hostId == null || relayedSessionLive) return false
        return lastAskedAtSeconds == null || nowSeconds - lastAskedAtSeconds >= MINIMUM_INTERVAL_SECONDS
    }

    /** The relay answers the smaller of the phone's and the host's remaining time, so it is asked about the host the user is likeliest to connect to. */
    fun hostToAsk(paired: List<String>, lastConnectedAtSeconds: Map<String, Double>): String? =
        paired.maxByOrNull { lastConnectedAtSeconds[it] ?: Double.NEGATIVE_INFINITY }
}
