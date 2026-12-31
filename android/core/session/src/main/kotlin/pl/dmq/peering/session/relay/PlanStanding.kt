package pl.dmq.peering.session.relay

/** Whether this account has a plan. Every paywall, offer and relay limit asks this value, so no two of them can disagree about who paid. */
enum class PlanStanding {
    /** The store has not answered, which is neither owing nor paid: nothing is locked, nothing is sold and no meter is drawn. */
    UNKNOWN,

    /** The store answered that nothing is bought. */
    NONE,
    PAID,
    ;

    /** Nothing connects until a plan is bought, so this is also the only one a paywall is put in front of. */
    val mustBuy: Boolean get() = this == NONE

    /** Relay time is counted down and a relayed picture stops a rung lower. */
    val isRelayLimited: Boolean get() = this == NONE

    companion object {
        fun of(hasPlan: Boolean): PlanStanding = if (hasPlan) PAID else NONE

        /** [override] is a plan picked by hand in a debug build, taken before anything the store says. */
        fun of(override: Boolean?, store: PlanStanding): PlanStanding = override?.let(::of) ?: store
    }
}
