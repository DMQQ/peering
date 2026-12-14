package pl.dmq.peering.session.hosts

import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.session.ports.PeerAddress

/**
 * The last address each paired host was reached at, so a dial can start before discovery has answered. A second instance
 * made with [tailnet] keeps the Tailscale addresses, which are dialled with the pin and raced with the relay.
 */
class RememberedLanAddresses(private val store: KeyValueStore, private val key: String = LAN_KEY) {
    @Synchronized
    fun addressOf(hostId: String): PeerAddress? = read()[hostId]?.let(::parse)

    @Synchronized
    fun remember(hostId: String, address: PeerAddress) {
        val entries = read()
        val text = "${address.host}$SEPARATOR${address.port}"
        if (entries[hostId] == text) return
        store.write(key, (entries + (hostId to text)).entries.joinToString("\n") { "${it.key}$SEPARATOR${it.value}" })
    }

    /** Drops what was kept for [hostId], so a network the host has left is not dialled again. */
    @Synchronized
    fun forget(hostId: String) {
        val entries = read()
        if (hostId !in entries) return
        store.write(key, (entries - hostId).entries.joinToString("\n") { "${it.key}$SEPARATOR${it.value}" })
    }

    private fun read(): Map<String, String> = store.read(key).orEmpty().lines()
        .mapNotNull { line -> line.split(SEPARATOR, limit = 2).takeIf { it.size == 2 } }
        .associate { it[0] to it[1] }

    private fun parse(text: String): PeerAddress? {
        val at = text.lastIndexOf(SEPARATOR)
        val port = text.substring(at + 1).toIntOrNull() ?: return null
        return if (at > 0) PeerAddress(text.substring(0, at), port) else null
    }

    companion object {
        private const val LAN_KEY = "remembered-lan-addresses"
        private const val TAILNET_KEY = "remembered-tailnet-addresses"
        private const val HOTSPOT_KEY = "remembered-hotspot-addresses"
        private const val SEPARATOR = "|"

        fun tailnet(store: KeyValueStore) = RememberedLanAddresses(store, TAILNET_KEY)

        fun hotspot(store: KeyValueStore) = RememberedLanAddresses(store, HOTSPOT_KEY)
    }
}
