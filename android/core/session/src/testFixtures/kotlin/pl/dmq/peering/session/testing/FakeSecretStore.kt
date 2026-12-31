package pl.dmq.peering.session.testing

import pl.dmq.peering.session.ports.SecretStore
import pl.dmq.peering.session.ports.StoredRead

/** An in-memory secret store. [writesSucceed] false makes every write report failure; [unreadable] is what every read answers while it is set, though writes still land. */
class FakeSecretStore : SecretStore {
    private val values = mutableMapOf<String, ByteArray>()

    var writesSucceed = true
    var unreadable: StoredRead.Unreadable? = null

    /** What is stored under [key], whether or not reads work. */
    fun stored(key: String): String? = values[key]?.decodeToString()

    override fun get(key: String): ByteArray? = if (unreadable == null) values[key] else null

    override fun read(key: String): StoredRead = unreadable ?: values[key]?.let { StoredRead.Found(it) } ?: StoredRead.Absent

    override fun keepAside(key: String): Boolean {
        values[key]?.let { values["$key.unreadable"] = it }
        return true
    }

    override fun put(key: String, value: ByteArray): Boolean {
        if (!writesSucceed) return false
        values[key] = value.copyOf()
        return true
    }

    override fun remove(key: String): Boolean {
        if (!writesSucceed) return false
        values.remove(key)
        return true
    }
}
