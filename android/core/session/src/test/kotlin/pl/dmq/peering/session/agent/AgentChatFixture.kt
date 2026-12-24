package pl.dmq.peering.session.agent

import pl.dmq.peering.session.agent.guard.AgentGuard
import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.wire.AgentEvent
import pl.dmq.peering.wire.AgentRequest
import pl.dmq.peering.wire.AgentSessionInfo
import pl.dmq.peering.wire.AgentSessionState
import pl.dmq.peering.wire.AgentStreamEvent
import pl.dmq.peering.wire.AgentStreamPayload

class MemoryStore : KeyValueStore {
    val values = mutableMapOf<String, String>()

    override fun read(key: String): String? = values[key]

    override fun write(key: String, value: String) {
        values[key] = value
    }
}

/** A chat named A, loaded with [payloads]; [sent] starts empty. */
class AgentChatFixture(
    vararg payloads: AgentStreamPayload,
    state: AgentSessionState = AgentSessionState.IDLE,
    val store: MemoryStore = MemoryStore(),
    var decisionsOnly: Boolean = false,
) {
    val sent = mutableListOf<AgentRequest>()
    val guard = AgentGuard(store, { decisionsOnly }) { sent += it }.also { it.attach("mac") }
    val chat = AgentChat(guard) { sent += it }

    val info = AgentSessionInfo("A", "claude", "Chat", "/work", state = state, lastIndex = 0, createdAt = 0.0)

    init {
        chat.onEvent(AgentEvent.Created(info))
        val events = payloads.mapIndexed { index, payload -> AgentStreamEvent(index + 1L, payload) }
        chat.onEvent(AgentEvent.Replay("A", events, isLast = true, truncatedAtFront = false))
        sent.clear()
    }
}
