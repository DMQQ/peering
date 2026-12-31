package pl.dmq.peering.session.clipboard

import kotlinx.serialization.Serializable
import kotlinx.serialization.SerializationException
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json
import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.session.ports.SecretStore
import pl.dmq.peering.session.storage.DamagedValue
import pl.dmq.peering.session.storage.StoredSlot

/** One text of the history as it is stored. */
@Serializable
class StoredClipboardText(val text: String, val at: Long, val direction: ClipboardDirection)

/** Where the clipboard history is kept: sealed, since people copy passwords. Builds before it kept the texts in the clear in [settings]. */
class ClipboardHistoryStore(secrets: SecretStore, private val settings: KeyValueStore) {
    // Damaged bytes start the history over instead of being kept aside: they may hold a password.
    private val slot = StoredSlot(secrets, "clipboard-history", TEXTS, JSON, DamagedValue.DISCARD)

    /** Null when the store cannot be read for now, so that nobody saves over it believing it empty. An older build's copy goes only once the sealed store holds it. */
    fun load(): List<StoredClipboardText>? {
        val stored = when (val loaded = slot.load()) {
            is StoredSlot.Loaded.Value -> loaded.value
            is StoredSlot.Loaded.Unreadable -> if (loaded.permanent) emptyList() else return null
            StoredSlot.Loaded.Nothing -> emptyList()
        }
        val old = settings.read(OLD_KEY)?.takeIf { it.isNotEmpty() } ?: return stored
        val known = stored.mapTo(mutableSetOf()) { it.text }
        val whole = stored + decoded(old).filterNot { it.text in known }
        if (!slot.save(whole)) return null
        settings.write(OLD_KEY, "")
        return whole
    }

    fun save(texts: List<StoredClipboardText>): Boolean = slot.save(texts)

    private fun decoded(old: String): List<StoredClipboardText> = try {
        JSON.decodeFromString(TEXTS, old)
    } catch (_: SerializationException) {
        emptyList()
    }

    private companion object {
        const val OLD_KEY = "clipboard_history"
        val TEXTS = ListSerializer(StoredClipboardText.serializer())
        val JSON = Json { ignoreUnknownKeys = true }
    }
}
