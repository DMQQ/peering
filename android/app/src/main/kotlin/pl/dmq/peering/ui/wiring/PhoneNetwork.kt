package pl.dmq.peering.ui.wiring

import pl.dmq.peering.session.ports.PeerAddress

/** One network the phone is attached to, as far as routing cares: whether it is Wi-Fi or wired, a VPN, and the addresses the phone holds on it. */
internal data class NetworkReading(val isLocal: Boolean, val isVpn: Boolean, val addresses: List<String>)

/**
 * What the phone knows about its own networks when it picks a route. [Unknown] is the answer before the system has
 * reported any network: on a local network, no hotspot, no tailnet, which is what dials assumed before these inputs existed.
 */
internal data class PhoneNetwork(val onLocalNetwork: Boolean, val onTailnet: Boolean, val hotspotSubnets: List<Ipv4Subnet>) {
    /** The host's remembered address when it lies on a network this phone is sharing as a hotspot. */
    fun hotspotAddress(remembered: PeerAddress?): PeerAddress? =
        remembered?.takeIf { address -> hotspotSubnets.any { it.contains(address.host) } }

    companion object {
        val Unknown = PhoneNetwork(onLocalNetwork = true, onTailnet = false, hotspotSubnets = emptyList())

        /** A phone is on a tailnet when a VPN holds one of Tailscale's addresses, which a plain VPN does not. */
        fun read(networks: Collection<NetworkReading>, hotspotSubnets: List<Ipv4Subnet>): PhoneNetwork {
            // Right after launch no callback has arrived yet, and "no local network" would skip the remembered LAN address.
            if (networks.isEmpty()) return Unknown.copy(hotspotSubnets = hotspotSubnets)
            return PhoneNetwork(
                onLocalNetwork = networks.any { it.isLocal && !it.isVpn },
                onTailnet = networks.any { reading -> reading.isVpn && reading.addresses.any(TailnetRange::contains) },
                hotspotSubnets = hotspotSubnets,
            )
        }
    }
}

/** `100.64.0.0/10` and `fd7a:115c:a1e0::/48`, the ranges Tailscale hands out. */
internal object TailnetRange {
    fun contains(host: String): Boolean {
        val bare = host.substringBefore('%').lowercase().removePrefix("::ffff:")
        val octets = ipv4Octets(bare)
        if (octets != null) return octets[0] == 100 && octets[1] in 64..127
        return bare.startsWith("fd7a:115c:a1e0:") || bare.startsWith("fd7a:115c:a1e0::")
    }
}

/** An IPv4 network, such as the one a hotspot hands out. */
internal data class Ipv4Subnet(val network: Int, val prefixLength: Int) {
    fun contains(host: String): Boolean {
        val octets = ipv4Octets(host.removePrefix("::ffff:")) ?: return false
        val mask = if (prefixLength == 0) 0 else -1 shl (32 - prefixLength)
        return pack(octets) and mask == network and mask
    }

    companion object {
        fun of(address: String, prefixLength: Int): Ipv4Subnet? {
            val octets = ipv4Octets(address) ?: return null
            return if (prefixLength in 0..32) Ipv4Subnet(pack(octets), prefixLength) else null
        }
    }
}

/** Interface names Android gives a phone's own hotspot, USB, Ethernet and Bluetooth tethering. */
internal fun isTetheringInterface(name: String): Boolean =
    TETHER_PREFIXES.any { name.startsWith(it) }

private val TETHER_PREFIXES = listOf("ap", "swlan", "softap", "rndis", "ncm", "bt-pan", "eth_tether")

private fun ipv4Octets(text: String): IntArray? {
    val parts = text.split('.')
    if (parts.size != 4) return null
    val octets = IntArray(4)
    for ((index, part) in parts.withIndex()) {
        octets[index] = part.toIntOrNull()?.takeIf { it in 0..255 } ?: return null
    }
    return octets
}

private fun pack(octets: IntArray): Int = (octets[0] shl 24) or (octets[1] shl 16) or (octets[2] shl 8) or octets[3]
