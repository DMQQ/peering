package pl.dmq.peering.session.path

/** An address one of the phone's own interfaces holds. */
data class InterfaceAddress(val interfaceName: String, val host: String)

/** The phone's interfaces and the address its packets to the internet leave from. */
data class PhoneAddresses(val interfaces: List<InterfaceAddress> = emptyList(), val sendingFrom: String? = null)

/** What the phone offers the computer to knock toward: its global IPv6 addresses only. */
object HostCandidates {
    /** iOS's list, with Android's name for a VPN tunnel. */
    private val SKIPPED_PREFIXES = listOf("tun", "utun", "ipsec", "awdl", "llw", "anpi")
    private const val LIMIT = 4

    /** `host:port`, IPv6 unbracketed. [sendingFrom] goes first: the computer's firewall matches only that address. */
    fun select(addresses: List<InterfaceAddress>, port: Int, sendingFrom: String? = null): List<String> {
        val global = addresses
            .filter { address -> SKIPPED_PREFIXES.none(address.interfaceName::startsWith) }
            .mapNotNull { AddressScope.canonical(it.host) }
            .filter { AddressScope.of(it) == AddressScope.GLOBAL && AddressScope.isNativeIpv6(it) }
            .distinct()
        val first = sendingFrom?.let(AddressScope::canonical)
        return global.sortedBy { if (it == first) 0 else 1 }.take(LIMIT).map { "$it:$port" }
    }

    /** Whether this phone has a Tailscale tunnel up. */
    fun onTailnet(addresses: List<InterfaceAddress>): Boolean =
        addresses.any { (it.interfaceName.startsWith("tun") || it.interfaceName.startsWith("utun")) && AddressScope.isInTailnetRange(it.host) }
}
