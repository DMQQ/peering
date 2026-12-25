package pl.dmq.peering.session.path

import java.net.InetAddress

/** Where a numeric address can be reached from. IPv4 may be written v4-mapped, and IPv6 may carry a `%interface`. */
enum class AddressScope {
    LOOPBACK,
    /** Meaningless without the interface, so never offered. */
    LINK_LOCAL,
    /** RFC 1918, carrier-grade NAT and IPv6 unique local: reachable only inside one network. */
    PRIVATE_NETWORK,
    GLOBAL,
    ;

    companion object {
        private val DOTTED_QUAD = Regex("""(\d{1,3}\.){3}\d{1,3}""")
        private val TAILSCALE_V6 = byteArrayOf(0xfd.toByte(), 0x7a, 0x11, 0x5c, 0xa1.toByte(), 0xe0.toByte())

        /** The bytes of a numeric address, four for a v4-mapped one; null for anything else, so no name is ever looked up. */
        fun bytes(host: String): ByteArray? {
            val bare = host.substringBefore('%')
            if (':' !in bare && !DOTTED_QUAD.matches(bare)) return null
            return runCatching { InetAddress.getByName(bare).address }.getOrNull()
        }

        /** One spelling for each address, so what quiche, the sockets and the computer write compare equal. */
        fun canonical(host: String): String? = bytes(host)?.let { InetAddress.getByAddress(it).hostAddress }

        /** Null for anything that is not a numeric unicast address. */
        fun of(host: String): AddressScope? {
            val bytes = bytes(host) ?: return null
            return if (bytes.size == 4) ofIpv4(bytes) else ofIpv6(bytes)
        }

        /** Tailscale's IPv6 range is its alone; its IPv4 one is carrier-grade NAT too, a tunnel only when this phone is on Tailscale. */
        fun isTailnet(host: String, thisDeviceOnTailnet: Boolean): Boolean =
            isInTailnetRange(host) && (thisDeviceOnTailnet || isNativeIpv6(host))

        /** In `100.64.0.0/10` or `fd7a:115c:a1e0::/48`. */
        fun isInTailnetRange(host: String): Boolean {
            val bytes = bytes(host) ?: return false
            if (bytes.size == 4) return isCarrierGradeNat(bytes)
            return bytes.copyOfRange(0, TAILSCALE_V6.size).contentEquals(TAILSCALE_V6)
        }

        /** IPv6 proper, not IPv4 written in IPv6 form. */
        fun isNativeIpv6(host: String): Boolean = bytes(host)?.size == 16

        private fun isCarrierGradeNat(bytes: ByteArray): Boolean =
            bytes[0].toInt() and 0xff == 100 && (bytes[1].toInt() and 0xff) in 64..127

        private fun ofIpv4(bytes: ByteArray): AddressScope? {
            val first = bytes[0].toInt() and 0xff
            val second = bytes[1].toInt() and 0xff
            return when {
                first == 0 || first == 127 -> LOOPBACK
                first == 169 && second == 254 -> LINK_LOCAL
                first >= 224 -> null
                first == 10 || (first == 192 && second == 168) || (first == 172 && second in 16..31) -> PRIVATE_NETWORK
                isCarrierGradeNat(bytes) -> PRIVATE_NETWORK
                else -> GLOBAL
            }
        }

        private fun ofIpv6(bytes: ByteArray): AddressScope? {
            val first = bytes[0].toInt() and 0xff
            return when {
                bytes.dropLast(1).all { it == 0.toByte() } -> LOOPBACK.takeIf { bytes.last() == 1.toByte() }
                first == 0xfe && bytes[1].toInt() and 0xc0 == 0x80 -> LINK_LOCAL
                first == 0xfc || first == 0xfd -> PRIVATE_NETWORK
                first in 0x20..0x3f -> GLOBAL
                else -> null
            }
        }
    }
}
