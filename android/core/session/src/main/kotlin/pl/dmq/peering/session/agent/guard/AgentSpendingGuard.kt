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

    /**
     * A cap typed on the phone, or null when the field is empty or not a positive number. A mark that is not
     * [decimalSeparator] separates thousands when groups of three follow it ("1,000"), and is taken for the decimal
     * mark otherwise ("2,5").
     */
    fun parsedCost(text: String, decimalSeparator: Char): Double? {
        val halves = text.replace("$", "").trim().split(decimalSeparator)
        if (halves.size > 2) return null
        var whole = halves[0]
        var fraction = halves.getOrElse(1) { "" }

        val groups = whole.split(GROUPING_MARK)
        if (groups.size > 1 && groups.drop(1).all { it.length == 3 }) {
            whole = groups.joinToString("")
        } else if (groups.size == 2 && halves.size == 1) {
            whole = groups[0]
            fraction = groups[1]
        }
        val digits = whole + fraction
        if (digits.isEmpty() || !digits.all { it in '0'..'9' }) return null
        return "$whole.${fraction}0".toDoubleOrNull()?.takeIf { it > 0 && it.isFinite() }
    }

    private val GROUPING_MARK = Regex("[.,'\u2019\\p{Zs}\\t]")

    /** 1 to 100, or null. */
    fun parsedPercent(text: String): Int? = text.trim().replace("%", "").toIntOrNull()?.takeIf { it in 1..100 }
}
