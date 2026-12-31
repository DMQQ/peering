package pl.dmq.peering.ssh.store

import kotlinx.serialization.builtins.ListSerializer
import pl.dmq.peering.session.ports.SecretStore
import pl.dmq.peering.session.storage.StoredSlot
import pl.dmq.peering.ssh.SshJson
import pl.dmq.peering.ssh.model.SshHost

/** The saved servers as one blob. Not secret, but the Keystore-sealed store is the one the app already has. */
class SshHostStore(secrets: SecretStore) {
    private val slot = StoredSlot(secrets, KEY, ListSerializer(SshHost.serializer()), SshJson)

    /** Null when the stored list cannot be read, which is not the same as there being no servers. */
    fun load(): List<SshHost>? = when (val loaded = slot.load()) {
        StoredSlot.Loaded.Nothing -> emptyList()
        is StoredSlot.Loaded.Value -> loaded.value
        is StoredSlot.Loaded.Unreadable -> null
    }

    /** The list after [change], or null when nothing was written: the stored list cannot be read for now, or the write failed. */
    fun update(change: (List<SshHost>) -> List<SshHost>): List<SshHost>? = slot.update(emptyList(), change)

    companion object {
        private const val KEY = "ssh.hosts"

        /** Most recently connected first, then never-connected in the order added. Sorted on read so the stored list keeps the order the user made. */
        fun ordered(hosts: List<SshHost>): List<SshHost> = hosts.sortedWith { left, right ->
            val l = left.lastConnectedAt
            val r = right.lastConnectedAt
            when {
                l != null && r != null -> r.compareTo(l)
                l != null -> -1
                r != null -> 1
                else -> left.createdAt.compareTo(right.createdAt)
            }
        }
    }
}
