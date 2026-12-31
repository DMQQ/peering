package pl.dmq.peering.session.history

import kotlinx.serialization.Serializable
import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.session.storage.StoredSlot

/** The chat or shell the person had open last, so the home screen can offer it again in one tap. */
@Serializable
data class LastActivity(val kind: Kind, val id: String, val hostId: String, val title: String, val openedAtSeconds: Long) {
    enum class Kind { Chat, Terminal }

    /** Three days: past that it is a different piece of work, and the computer has likely closed it. */
    fun isFresh(nowSeconds: Long): Boolean = nowSeconds - openedAtSeconds < FRESHNESS_SECONDS
}

private const val FRESHNESS_SECONDS = 3L * 24 * 3600

class LastActivityStore(private val store: KeyValueStore) {
    private val slot = StoredSlot(store, KEY, LastActivity.serializer())

    fun load(): LastActivity? = (slot.load() as? StoredSlot.Loaded.Value)?.value

    fun save(activity: LastActivity) {
        slot.save(activity)
    }

    /** A closed chat or shell is not worth offering: only its own record is cleared. */
    fun clear(id: String) {
        if (load()?.id == id) store.remove(KEY)
    }

    fun forgetComputer(hostId: String) {
        if (load()?.hostId == hostId) store.remove(KEY)
    }

    /** What the home screen offers: recent, and on a computer that is still paired. */
    fun toResume(nowSeconds: Long, pairedHostIds: Collection<String>): LastActivity? =
        load()?.takeIf { it.isFresh(nowSeconds) && it.hostId in pairedHostIds }

    private companion object {
        const val KEY = "last-activity"
    }
}
