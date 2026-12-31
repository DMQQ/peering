package pl.dmq.peering.billing

import kotlinx.coroutines.flow.StateFlow
import pl.dmq.peering.session.relay.PlanStanding
import pl.dmq.peering.session.relay.RelayEntitlement

/** The plan as this phone knows it, and what the relay is sent with. */
interface Billing {
    /** What Play says this account has bought. */
    val plan: StateFlow<PlanStanding>

    /** The entitlement each relayed session presents: the active purchase, or none. */
    fun entitlement(): RelayEntitlement
}
