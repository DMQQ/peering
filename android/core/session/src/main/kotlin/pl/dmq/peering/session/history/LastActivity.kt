package pl.dmq.peering.session.history

import kotlinx.serialization.Serializable
import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.Json
import pl.dmq.peering.session.ports.KeyValueStore

/** The chat or shell the person had open last, so the home screen can offer it again in one tap. */
@Serializable
data class LastActivity(val kind: Kind, val id: String, val hostId: String, val title: String, val openedAtSeconds: Long) {
    enum class Kind { Chat, Terminal }

    /** Three days: past that it is a different piece of work, and the computer has likely closed it. */
    fun isFresh(nowSeconds: Long): Boolean = nowSeconds - openedAtSeconds < FRESHNESS_SECONDS
}

private const val FRESHNESS_SECONDS = 3L * 24 * 3600

class LastActivityStore(private val store: KeyValueStore) {
    fun load(): LastActivity? {
        val text = store.read(KEY)?.takeIf { it.isNotEmpty() } ?: return null
        return try {
            Json.decodeFromString(LastActivity.serializer(), text)
        } catch (unreadable: SerializationException) {
            null
        }
    }

    fun save(activity: LastActivity) = store.write(KEY, Json.encodeToString(LastActivity.serializer(), activity))

    /** A closed chat or shell is not worth offering: only its own record is cleared. */
    fun clear(id: String) {
        if (load()?.id == id) store.write(KEY, "")
    }

    /** What the home screen offers: recent, and on a computer that is still paired. */
    fun toResume(nowSeconds: Long, pairedHostIds: Collection<String>): LastActivity? =
        load()?.takeIf { it.isFresh(nowSeconds) && it.hostId in pairedHostIds }

    private companion object {
        const val KEY = "last-activity"
    }
}
