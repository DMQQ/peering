package pl.dmq.peering.session.path

import pl.dmq.peering.session.ports.PeerAddress

/** An address the computer may be reached at, with the kind of path it would be. */
data class Candidate(val address: PeerAddress, val kind: PathKind) {
    companion object {
        /** A public IPv4 address means different things by source, so the caller names it with [publicIpv4]. */
        fun kindOf(address: PeerAddress, publicIpv4: PathKind, onTailnet: Boolean): PathKind {
            if (AddressScope.isTailnet(address.host, onTailnet)) return PathKind.TAILNET
            return when (AddressScope.of(address.host)) {
                AddressScope.PRIVATE_NETWORK -> PathKind.LAN
                AddressScope.GLOBAL -> if (AddressScope.isNativeIpv6(address.host)) PathKind.IPV6 else publicIpv4
                AddressScope.LOOPBACK, AddressScope.LINK_LOCAL, null -> PathKind.PUNCHED
            }
        }

        /** An address the computer announced, or null when it is not worth a knock or a probe. */
        fun announced(address: PeerAddress, onTailnet: Boolean): Candidate? = when (AddressScope.of(address.host)) {
            AddressScope.PRIVATE_NETWORK, AddressScope.GLOBAL -> Candidate(address, kindOf(address, PathKind.FORWARD, onTailnet))
            AddressScope.LOOPBACK, AddressScope.LINK_LOCAL, null -> null
        }

        /** Splits `host:port` at the last colon; anything else is null, so a malformed announcement is dropped. */
        fun parse(text: String): PeerAddress? {
            val colon = text.lastIndexOf(':')
            if (colon <= 0) return null
            val port = text.substring(colon + 1).toIntOrNull()?.takeIf { it in 1..MAX_PORT } ?: return null
            val host = AddressScope.canonical(text.substring(0, colon).removePrefix("[").removeSuffix("]")) ?: return null
            return PeerAddress(host, port)
        }

        private const val MAX_PORT = 65_535
    }
}
