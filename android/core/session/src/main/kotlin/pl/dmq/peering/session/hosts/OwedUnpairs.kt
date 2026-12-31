package pl.dmq.peering.session.hosts

import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer
import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.session.storage.StoredSlot
import pl.dmq.peering.wire.fromBase64
import pl.dmq.peering.wire.toBase64

/** The hosts forgotten here that have not been told to unpair this phone, each with the public key that proves it is that host. Its pin is already gone. */
class OwedUnpairs(store: KeyValueStore) {
    private val slot = StoredSlot(store, "owed-unpairs", MapSerializer(String.serializer(), String.serializer()))
    private var keys = slot.valueOr(emptyMap())

    @Synchronized
    fun owe(hostId: String, publicKey: ByteArray) = replaceWith(keys + (hostId to publicKey.toBase64()))

    @Synchronized
    fun clear(hostId: String) {
        if (hostId in keys) replaceWith(keys - hostId)
    }

    @Synchronized
    fun keyOf(hostId: String): ByteArray? = keys[hostId]?.fromBase64()

    /** The hosts to dial now: on this network, not already being told, and not tried in the last minute, so one that refuses is not dialled at every discovery report. */
    @Synchronized
    fun due(nearby: Set<String>, underWay: Set<String>, lastAttempts: Map<String, Double>, nowSeconds: Double): List<String> =
        keys.keys.filter { it in nearby && it !in underWay }
            .filter { hostId -> lastAttempts[hostId]?.let { nowSeconds - it >= RETRY_SECONDS } ?: true }
            .sorted()

    private fun replaceWith(next: Map<String, String>) {
        keys = next
        slot.save(next)
    }

    private companion object {
        const val RETRY_SECONDS = 60.0
    }
}
