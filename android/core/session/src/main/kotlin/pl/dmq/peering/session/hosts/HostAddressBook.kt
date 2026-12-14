package pl.dmq.peering.session.hosts

import pl.dmq.peering.session.ports.PeerAddress

/**
 * Keeps the addresses a Mac announced for its Tailscale and phone-hotspot networks, so a later dial can reach it with no
 * relay time and no discovery. Every announcement replaces both, so none is kept from a network the Mac has left.
 */
class HostAddressBook(private val tailnet: RememberedLanAddresses, private val hotspot: RememberedLanAddresses) {
    fun record(hostId: String, announced: List<String>) {
        val parsed = announced.mapNotNull(::parse)
        replace(tailnet, hostId, parsed.firstOrNull { isTailnet(it.host) && !it.host.contains(':') } ?: parsed.firstOrNull { isTailnet(it.host) })
        replace(hotspot, hostId, parsed.firstOrNull { isHotspotClient(it.host) })
    }

    private fun replace(book: RememberedLanAddresses, hostId: String, address: PeerAddress?) {
        if (address != null) book.remember(hostId, address) else book.forget(hostId)
    }

    companion object {
        /** Splits `host:port`, refusing anything else, so a malformed announcement is dropped rather than dialled. */
        fun parse(entry: String): PeerAddress? {
            val colon = entry.lastIndexOf(':')
            if (colon <= 0) return null
            val port = entry.substring(colon + 1).toIntOrNull()?.takeIf { it in 1..65_535 } ?: return null
            return PeerAddress(entry.substring(0, colon), port)
        }

        /** `100.64.0.0/10` and `fd7a:115c:a1e0::/48`, the ranges Tailscale hands out. */
        fun isTailnet(host: String): Boolean {
            val bare = host.substringBefore('%').lowercase().removePrefix("::ffff:")
            val octets = bare.split('.').mapNotNull { it.toIntOrNull() }
            if (octets.size == 4) return octets[0] == 100 && octets[1] in 64..127
            return bare.startsWith("fd7a:115c:a1e0:")
        }

        /** The subnet iOS gives hotspot clients, 172.20.10.2 to .14, which a Mac sharing from an iPhone announces. */
        fun isHotspotClient(host: String): Boolean {
            val parts = host.removePrefix("::ffff:").split('.')
            if (parts.size != 4 || parts[0] != "172" || parts[1] != "20" || parts[2] != "10") return false
            return parts[3].toIntOrNull() in 2..14
        }
    }
}
