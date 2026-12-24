package pl.dmq.peering.wire

import kotlinx.serialization.Serializable

/** A chat's limit: past it, messages waiting behind a turn are held until the person sends one on. */
@Serializable
data class AgentSpendingCap(
    val costUSD: Double? = null,
    /** Of the context window, 1 to 100. */
    val contextPercent: Int? = null,
) {
    val isEmpty: Boolean get() = costUSD == null && contextPercent == null
}
