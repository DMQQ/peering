package pl.dmq.peering.ssh.store

import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer
import pl.dmq.peering.session.ports.SecretStore
import pl.dmq.peering.session.storage.StoredSlot
import pl.dmq.peering.ssh.SshJson

/** Each server's last lines, for its card. */
class SshPreviewStore(secrets: SecretStore) {
    private val slot = StoredSlot(secrets, KEY, MapSerializer(String.serializer(), ListSerializer(String.serializer())), SshJson)

    fun all(): Map<String, List<String>> = slot.valueOr(emptyMap())

    fun save(lines: List<String>, hostId: String) {
        slot.update(emptyMap()) { it + (hostId to lines) }
    }

    fun remove(hostId: String) {
        if (hostId in all()) slot.update(emptyMap()) { it - hostId }
    }

    private companion object {
        const val KEY = "ssh.previews"
    }
}
