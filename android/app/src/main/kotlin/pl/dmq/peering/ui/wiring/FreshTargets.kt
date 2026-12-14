package pl.dmq.peering.ui.wiring

import pl.dmq.peering.session.controller.ConnectTarget
import pl.dmq.peering.session.hosts.RememberedLanAddresses
import pl.dmq.peering.session.ports.PeerAddress

/**
 * Rebuilds a paired target from what the phone knows now. A session lives through Wi-Fi, cellular and hotspot changes, and
 * the target it began with would keep dialling for the network it left.
 */
internal class FreshTargets(
    private val discoveredAddress: (hostId: String) -> PeerAddress?,
    private val lanAddresses: RememberedLanAddresses,
    private val tailnetAddresses: RememberedLanAddresses,
    private val hotspotAddresses: RememberedLanAddresses,
    private val phoneNetwork: () -> PhoneNetwork,
) {
    fun refresh(given: ConnectTarget): ConnectTarget {
        if (given !is ConnectTarget.Paired || given.relayChosen) return given
        return pairedTarget(
            given.hostId,
            discoveredAddress(given.hostId),
            lanAddresses.addressOf(given.hostId),
            given.relayAllowed,
            phoneNetwork(),
            tailnetAddresses.addressOf(given.hostId),
            hotspotAddresses.addressOf(given.hostId),
        )
    }
}
