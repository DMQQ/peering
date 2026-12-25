package pl.dmq.peering.session.agent.guard

import kotlin.math.roundToInt
import pl.dmq.peering.wire.AgentSpendingCap
import pl.dmq.peering.wire.AgentUsage

/** Whether a chat has gone past the cap set for it, and so whether its waiting messages may go on their own. */
object AgentSpendingGuard {
    sealed class Overrun {
        data class Cost(val spentUSD: Double, val capUSD: Double) : Overrun()

        data class Context(val percent: Int, val capPercent: Int) : Overrun()
    }

    /** Cost is checked first. Null with no cap or nothing reported to compare. */
    fun overrun(cap: AgentSpendingCap?, usage: AgentUsage?): Overrun? {
        if (cap == null || usage == null) return null
        val capUSD = cap.costUSD
        val spent = usage.costUSD
        if (capUSD != null && spent != null && spent >= capUSD) return Overrun.Cost(spent, capUSD)
        val capPercent = cap.contextPercent ?: return null
        val used = usage.contextUsedTokens ?: return null
        val window = usage.contextWindowTokens ?: return null
        if (window <= 0 || used < 0) return null
        val percent = (minOf(used.toDouble() / window, 1.0) * 100).roundToInt()
        return if (percent >= capPercent) Overrun.Context(percent, capPercent) else null
    }

    /** A cap typed on the phone, or null when the field is empty or not a positive number. */
    fun parsedCost(text: String, decimalSeparator: Char): Double? {
        val normalised = text.trim().replace("$", "").replace(decimalSeparator, '.')
        return normalised.toDoubleOrNull()?.takeIf { it > 0 && it.isFinite() }
    }

    /** 1 to 100, or null. */
    fun parsedPercent(text: String): Int? = text.trim().replace("%", "").toIntOrNull()?.takeIf { it in 1..100 }
}
