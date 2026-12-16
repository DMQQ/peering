package pl.dmq.peering.session.unlock

import pl.dmq.peering.session.ports.SecretStore
import pl.dmq.peering.session.ports.StoredRead

/** One saved password per computer, in the platform's sealed secret store and nowhere else. Never logged. */
class MacPasswordStore(private val secrets: SecretStore) {
    /** False when the write did not persist; the password can still be typed once. */
    fun save(password: String, hostId: String): Boolean = secrets.put(key(hostId), password.encodeToByteArray())

    fun password(hostId: String): String? = (secrets.read(key(hostId)) as? StoredRead.Found)?.bytes?.decodeToString()

    fun hasPassword(hostId: String): Boolean = secrets.read(key(hostId)) is StoredRead.Found

    fun forget(hostId: String): Boolean = secrets.remove(key(hostId))

    /** The store keeps each value in a file named by its key, so the host id is written as hex rather than trusted as a file name. */
    private fun key(hostId: String) = "mac-password." + hostId.encodeToByteArray().joinToString("") { "%02x".format(it) }
}
