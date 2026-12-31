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
        private const val UNKNOWN_WINDOW = "unknown"
        private const val APPLE_EPOCH_OFFSET_SECONDS = 978_307_200L

        fun current(limits: List<AgentUsageLimit>): AgentLimitWarning? {
            val window = fiveHour(limits) ?: return null
            val used = percent(window)
            val threshold = THRESHOLDS.lastOrNull { used >= it } ?: return null
            val windowID = window.resetsAt?.let { (it.toLong() + APPLE_EPOCH_OFFSET_SECONDS).toString() } ?: UNKNOWN_WINDOW
            return AgentLimitWarning(threshold, window.resetsAt, "$windowID-$threshold")
        }

        /**
         * [given] without the warnings of a window that has ended. Windows without a reset time share one name, so use
         * falling back below the first threshold is the only sign that a new one began.
         */
        fun withoutEndedWindow(limits: List<AgentUsageLimit>, given: Set<String>): Set<String> {
            val window = fiveHour(limits) ?: return given
            if (window.resetsAt != null || percent(window) >= THRESHOLDS.first()) return given
            return given.filterNot { it.startsWith(UNKNOWN_WINDOW) }.toSet()
        }

        private fun fiveHour(limits: List<AgentUsageLimit>) = limits.firstOrNull { it.label == FIVE_HOURS }

        private fun percent(window: AgentUsageLimit) = (window.usedFraction * 100).roundToInt()
    }
}
