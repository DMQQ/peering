package pl.dmq.peering.session.agent.guard

import kotlinx.serialization.SerializationException
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.json.Json
import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.wire.AgentSpendingCap

/** What the phone remembers for the spending guard: each chat's cap, and which limit warnings it gave or saw closed. */
class AgentGuardStore(private val store: KeyValueStore) {
    /** Caps are kept per computer, since each drops them against only its own chats. */
    fun caps(hostID: String): Map<String, AgentSpendingCap> =
        decoded(capsKey(hostID), MapSerializer(String.serializer(), AgentSpendingCap.serializer())).orEmpty()

    /** An empty cap is the same as none, and is removed. */
    fun setCap(hostID: String, sessionID: String, cap: AgentSpendingCap?) {
        val stored = caps(hostID)
        write(hostID, if (cap == null || cap.isEmpty) stored - sessionID else stored + (sessionID to cap))
    }

    fun keepCaps(hostID: String, sessionIDs: Set<String>) {
        val stored = caps(hostID)
        val kept = stored.filterKeys { it in sessionIDs }
        if (kept.size != stored.size) write(hostID, kept)
    }

    val givenWarnings: Set<String> get() = warnings(GIVEN_KEY)

    /** Warnings closed in a chat, so the banner stays down for that threshold and window. */
    val dismissedWarnings: Set<String> get() = warnings(DISMISSED_KEY)

    fun recordGiven(key: String) = record(GIVEN_KEY, key)

    fun dismiss(key: String) = record(DISMISSED_KEY, key)

    private fun warnings(name: String): Set<String> = decoded(name, ListSerializer(String.serializer())).orEmpty().toSet()

    private fun record(name: String, key: String) {
        val kept = (warnings(name) + key).sorted().takeLast(KEPT_WARNINGS)
        store.write(name, Json.encodeToString(ListSerializer(String.serializer()), kept))
    }

    private fun write(hostID: String, caps: Map<String, AgentSpendingCap>) {
        store.write(capsKey(hostID), Json.encodeToString(MapSerializer(String.serializer(), AgentSpendingCap.serializer()), caps))
    }

    private fun <T> decoded(key: String, serializer: kotlinx.serialization.KSerializer<T>): T? {
        val text = store.read(key) ?: return null
        return try {
            Json.decodeFromString(serializer, text)
        } catch (unreadable: SerializationException) {
            null
        }
    }

    private fun capsKey(hostID: String) = "$CAPS_KEY.$hostID"

    private companion object {
        const val CAPS_KEY = "agent_spending_caps"
        const val GIVEN_KEY = "agent_limit_warnings_given"
        const val DISMISSED_KEY = "agent_limit_warnings_dismissed"
        const val KEPT_WARNINGS = 40
    }
}
