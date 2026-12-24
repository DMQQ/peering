package pl.dmq.peering.ssh.store

import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer
import pl.dmq.peering.session.ports.SecretStore

/** Each server's last lines, for its card. */
class SshPreviewStore(secrets: SecretStore) {
    private val blob = JsonSecretBlob(
        secrets,
        KEY,
        MapSerializer(String.serializer(), ListSerializer(String.serializer())),
        emptyMap(),
    )

    fun all(): Map<String, List<String>> = blob.load()

    fun save(lines: List<String>, hostId: String) {
        blob.save(all() + (hostId to lines))
    }

    fun remove(hostId: String) {
        val current = all()
        if (hostId in current) blob.save(current - hostId)
    }

    private companion object {
        const val KEY = "ssh.previews"
    }
}
