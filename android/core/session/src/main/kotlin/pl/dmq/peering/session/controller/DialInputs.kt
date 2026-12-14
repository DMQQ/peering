package pl.dmq.peering.session.controller

import pl.dmq.peering.session.ports.PeerAddress

/**
 * What is known when the user asks to reach a paired host. [discovered] is an address seen on the network now,
 * [remembered] one seen on an earlier day, [hotspot] and [tailnet] the host's addresses on those networks. [pairElsewhere] is the user choosing to skip the local network.
 */
data class DialInputs(
    val discovered: PeerAddress?,
    val remembered: PeerAddress?,
    val relayAllowed: Boolean,
    val pairElsewhere: Boolean = false,
    /** The address the host announced on this phone's own hotspot, if it did. */
    val hotspot: PeerAddress? = null,
    /** The host's Tailscale address, set only while this phone is on a tailnet. */
    val tailnet: PeerAddress? = null,
    /** Wi-Fi or wired. A phone sharing its own connection as a hotspot reports cellular. */
    val phoneOnLocalNetwork: Boolean = true,
)
