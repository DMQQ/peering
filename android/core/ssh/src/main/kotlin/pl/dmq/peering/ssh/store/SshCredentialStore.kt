package pl.dmq.peering.ssh.store

import pl.dmq.peering.session.ports.SecretStore
import pl.dmq.peering.ssh.model.SshCredential

/** One blob holding a map, so "does this host have a saved password" is not a Keystore decryption per row. */
class SshCredentialStore(secrets: SecretStore) {
    private val entries = SealedEntries(secrets, KEY, SshCredential.serializer())

    /** Empty while the store cannot be read, which asks for the password again; the save that follows is refused, so what could not be read is kept. */
    fun all(): Map<String, SshCredential> = entries.load().orEmpty()

    fun credential(hostId: String): SshCredential? = all()[hostId]

    fun hasCredential(hostId: String): Boolean = credential(hostId) != null

    /** The result matters: the caller tells the user "saved" or "you will be asked again" from it. */
    fun save(credential: SshCredential, hostId: String): Boolean = entries.set(credential, hostId)

    fun remove(hostId: String): Boolean = entries.remove(hostId)

    private companion object {
        const val KEY = "ssh.credentials"
    }
}
