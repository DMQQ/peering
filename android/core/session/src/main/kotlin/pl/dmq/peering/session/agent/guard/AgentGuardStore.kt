package pl.dmq.peering.session.agent.guard

import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer
import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.session.storage.StoredSlot
import pl.dmq.peering.wire.AgentSpendingCap

/** What the phone remembers for the spending guard: each chat's cap, and which limit warnings it gave or saw closed. */
class AgentGuardStore(private val store: KeyValueStore) {
    /** Caps are kept per computer, since each drops them against only its own chats. */
    fun caps(hostID: String): Map<String, AgentSpendingCap> = capsSlot(hostID).valueOr(emptyMap())

    /** An empty cap is the same as none, and is removed. */
    fun setCap(hostID: String, sessionID: String, cap: AgentSpendingCap?) {
        capsSlot(hostID).update(emptyMap()) { stored ->
            if (cap == null || cap.isEmpty) stored - sessionID else stored + (sessionID to cap)
        }
    }

    fun forgetCaps(hostID: String) = store.remove("$CAPS_KEY.$hostID")

    fun keepCaps(hostID: String, sessionIDs: Set<String>) {
        val stored = caps(hostID)
        val kept = stored.filterKeys { it in sessionIDs }
        if (kept.size != stored.size) capsSlot(hostID).save(kept)
    }

    val givenWarnings: Set<String> get() = warnings(GIVEN_KEY)

    /** Warnings closed in a chat, so the banner stays down for that threshold and window. */
    val dismissedWarnings: Set<String> get() = warnings(DISMISSED_KEY)

    fun keepGiven(kept: (Set<String>) -> Set<String>) {
        val given = givenWarnings
        val left = kept(given)
        if (left.size != given.size) warningsSlot(GIVEN_KEY).save(left.sorted())
    }

    fun recordGiven(key: String) = record(GIVEN_KEY, key)

    fun dismiss(key: String) = record(DISMISSED_KEY, key)

    private fun warnings(name: String): Set<String> = warningsSlot(name).valueOr(emptyList()).toSet()

    private fun record(name: String, key: String) {
        warningsSlot(name).update(emptyList()) { stored -> (stored.toSet() + key).sorted().takeLast(KEPT_WARNINGS) }
    }

    private fun capsSlot(hostID: String) =
        StoredSlot(store, "$CAPS_KEY.$hostID", MapSerializer(String.serializer(), AgentSpendingCap.serializer()))

    private fun warningsSlot(name: String) = StoredSlot(store, name, ListSerializer(String.serializer()))

    private companion object {
        const val CAPS_KEY = "agent_spending_caps"
        const val GIVEN_KEY = "agent_limit_warnings_given"
        const val DISMISSED_KEY = "agent_limit_warnings_dismissed"
        const val KEPT_WARNINGS = 40
    }
}
