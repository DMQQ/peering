package pl.dmq.peering.feature.paywall

/** Relay time the free plan gets each day. Paid plans have no daily limit. */
const val FREE_DAILY_RELAY_SECONDS = 30L * 60L

/** How much relay time today has used. [usedSeconds] comes from the session layer; nothing is counted down for a paid plan or before the store has answered. */
data class RelayAllowance(
    val usedSeconds: Long,
    val isMetered: Boolean,
    val dailyLimitSeconds: Long = FREE_DAILY_RELAY_SECONDS,
) {
    val remainingSeconds: Long get() = (dailyLimitSeconds - usedSeconds).coerceAtLeast(0)

    val isSpent: Boolean get() = isMetered && remainingSeconds == 0L
}
