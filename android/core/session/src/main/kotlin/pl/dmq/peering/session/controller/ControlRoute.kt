package pl.dmq.peering.session.controller

import pl.dmq.peering.session.ports.PeerAddress
import pl.dmq.peering.session.relay.ControlHandoff

/** Where a connection is dialled: straight to a LAN address, through the relay with its token, or to the LAN picture lane. */
sealed interface ControlRoute {
    data class Direct(val address: PeerAddress) : ControlRoute

    /**
     * Through the relay. A TCP connection dials [handoff]; a QUIC one dials the relay's UDP port, [video], with [videoToken] in
     * front of every packet.
     */
    data class Relayed(val handoff: ControlHandoff, val video: PeerAddress, val videoToken: ByteArray) : ControlRoute

    /** The second TCP connection of a local session, which carries only the picture. It dials like [Direct]. */
    data class Video(val address: PeerAddress) : ControlRoute
}
