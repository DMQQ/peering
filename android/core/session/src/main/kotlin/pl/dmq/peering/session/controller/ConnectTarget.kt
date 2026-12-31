package pl.dmq.peering.session.controller

import pl.dmq.peering.session.history.SessionRecord
import pl.dmq.peering.session.ports.PeerAddress

/** The host a session connects to, and how the phone reaches it. */
sealed interface ConnectTarget {
    /** The Mac's id when the phone knows it, or null for a host dialled by address alone. */
    val hostId: String?

    /** The route the session is expected to take. */
    val path: SessionRecord.Path

    /** Whether a session with this host may go through the relay. */
    val relayAllowed: Boolean

    /** A host on the local network at [address]. [hostId] is set when the phone already knows which Mac it dials. */
    data class Lan(val address: PeerAddress, override val hostId: String? = null) : ConnectTarget {
        override val relayAllowed: Boolean get() = false
        override val path: SessionRecord.Path get() = SessionRecord.Path.LAN
    }

    /** A host reached through the relay, which must already be paired. */
    data class Relay(override val hostId: String) : ConnectTarget {
        override val relayAllowed: Boolean get() = true
        override val path: SessionRecord.Path get() = SessionRecord.Path.RELAY
    }

    /**
     * A host the phone has not paired with yet, looked for on the local network. [qrSecret] comes from a scanned code.
     * With [relayAllowed] the relay is dialled when the local network fails or never sees the host.
     */
    class Pairing(override val hostId: String, val qrSecret: ByteArray? = null, override val relayAllowed: Boolean = false) : ConnectTarget {
        override val path: SessionRecord.Path get() = SessionRecord.Path.LAN
    }

    /**
     * A paired host reached by the best route available: the local network when [discovered] or [remembered] says where
     * the host is, with the relay behind it when [relayAllowed].
     */
    data class Paired(
        override val hostId: String,
        val discovered: PeerAddress?,
        val remembered: PeerAddress?,
        override val relayAllowed: Boolean,
        /** The address the host announced on this phone's own hotspot. */
        val hotspot: PeerAddress? = null,
        /** The host's remembered Tailscale address, dialled with the pin while this phone is on a tailnet and raced with the relay. */
        val tailnet: PeerAddress? = null,
        /** Wi-Fi or wired; a phone sharing its connection as a hotspot reports cellular, which makes [hotspot] the local route. */
        val phoneOnLocalNetwork: Boolean = true,
        /** The person chose the relay for this session, so no redial turns to a local address. */
        val relayChosen: Boolean = false,
    ) : ConnectTarget {
        override val path: SessionRecord.Path
            get() = if (discovered != null || remembered != null || hotspot != null || tailnet != null) SessionRecord.Path.LAN else SessionRecord.Path.RELAY
    }
}
