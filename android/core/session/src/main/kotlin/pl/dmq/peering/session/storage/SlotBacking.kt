package pl.dmq.peering.session.storage

import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.session.ports.SecretStore
import pl.dmq.peering.session.ports.StoredRead

/** Where a [StoredSlot] keeps its bytes. */
interface SlotBacking {
    fun read(): StoredRead

    /** False when the write did not persist. */
    fun write(bytes: ByteArray): Boolean

    /** Keeps a copy of what is stored, readable or not, where a later write does not reach it. False when it could not. */
    fun keepAside(): Boolean
}

/** One key of the phone's settings. Empty text is nothing stored, since such a store cannot remove a key. */
class SettingBacking(private val store: KeyValueStore, private val key: String) : SlotBacking {
    override fun read(): StoredRead =
        store.read(key)?.takeIf { it.isNotEmpty() }?.let { StoredRead.Found(it.encodeToByteArray()) } ?: StoredRead.Absent

    override fun write(bytes: ByteArray): Boolean {
        store.write(key, bytes.decodeToString())
        return true
    }

    override fun keepAside(): Boolean {
        store.read(key)?.let { store.write("$key.unreadable", it) }
        return true
    }
}

/**
 * One key of the sealed store. Each read there is a decryption and the screens ask often, so the bytes are held after
 * the first read that worked. This process is the only writer.
 */
class SealedBacking(private val secrets: SecretStore, private val key: String) : SlotBacking {
    private var held: StoredRead? = null

    @Synchronized
    override fun read(): StoredRead = held ?: secrets.read(key).also { if (it !is StoredRead.Unreadable) held = it }

    @Synchronized
    override fun write(bytes: ByteArray): Boolean {
        val stored = secrets.put(key, bytes)
        if (stored) held = StoredRead.Found(bytes)
        return stored
    }

    override fun keepAside(): Boolean = secrets.keepAside(key)
}
