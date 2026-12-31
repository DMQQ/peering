package pl.dmq.peering.ssh.store

import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer
import pl.dmq.peering.session.ports.SecretStore
import pl.dmq.peering.session.storage.DamagedValue
import pl.dmq.peering.session.storage.StoredSlot
import pl.dmq.peering.ssh.SshJson

/**
 * One sealed value holding a map, the shape the SSH secrets share. A map that cannot be read is not an empty one: every
 * change reads first and refuses, damaged or not, so a save never replaces what it could not see.
 */
internal class SealedEntries<V : Any>(secrets: SecretStore, key: String, value: KSerializer<V>) {
    private val slot = StoredSlot(secrets, key, MapSerializer(String.serializer(), value), SshJson, DamagedValue.REFUSE)

    /** Null while the entries cannot be read, which is not the same as there being none. */
    fun load(): Map<String, V>? = when (val loaded = slot.load()) {
        StoredSlot.Loaded.Nothing -> emptyMap()
        is StoredSlot.Loaded.Value -> loaded.value
        is StoredSlot.Loaded.Unreadable -> null
    }

    /** False when nothing was stored. */
    fun set(value: V, key: String): Boolean = slot.update(emptyMap()) { it + (key to value) } != null

    /** True when the entry is gone afterwards, including when it was never there. */
    fun remove(key: String): Boolean {
        val entries = load() ?: return false
        return key !in entries || slot.update(emptyMap()) { it - key } != null
    }
}
