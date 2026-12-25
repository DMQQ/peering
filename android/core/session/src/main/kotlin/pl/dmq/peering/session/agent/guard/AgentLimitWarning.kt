package pl.dmq.peering.session.agent.guard

import kotlin.math.roundToInt
import pl.dmq.peering.wire.AgentUsageLimit

/** The warnings before the account's five-hour window runs out: one at each threshold, once per window. */
data class AgentLimitWarning(
    val percent: Int,
    /** Seconds since 2001-01-01, as the wire has it. */
    val resetsAt: Double?,
    /** Names the window and the threshold, so a warning is never given twice and a new window starts clean. */
    val key: String,
) {
    companion object {
        private val THRESHOLDS = listOf(80, 95)
        private const val FIVE_HOURS = "5 hours"
        private const val APPLE_EPOCH_OFFSET_SECONDS = 978_307_200L

        fun current(limits: List<AgentUsageLimit>): AgentLimitWarning? {
            val window = limits.firstOrNull { it.label == FIVE_HOURS } ?: return null
            val used = (window.usedFraction * 100).roundToInt()
            val threshold = THRESHOLDS.lastOrNull { used >= it } ?: return null
            val windowID = window.resetsAt?.let { (it.toLong() + APPLE_EPOCH_OFFSET_SECONDS).toString() } ?: "unknown"
            return AgentLimitWarning(threshold, window.resetsAt, "$windowID-$threshold")
        }
    }
}
