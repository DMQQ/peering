package pl.dmq.peering.background

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import pl.dmq.peering.session.agent.AgentChatState
import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.session.terminal.TerminalsState
import pl.dmq.peering.ui.wiring.ActiveSession

/** What the background story reads of the running session. The chats and shells exist once the computer has declared them. */
internal data class LiveSession(
    val phase: SessionPhase,
    val hostId: String?,
    val chats: AgentChatState?,
    val terminals: TerminalsState?,
    /** What the person or the computer calls it; null when neither is known yet. */
    val name: String? = null,
    val openCount: Int = 1,
)

/** The chats and shells are looked up again whenever the phase changes, because they appear when the session becomes ready. */
@OptIn(ExperimentalCoroutinesApi::class)
internal fun liveSessions(
    active: Flow<ActiveSession?>,
    open: Flow<List<ActiveSession>>,
    nameOf: (String) -> String?,
): Flow<LiveSession?> {
    val live = active.flatMapLatest { session -> session?.let { follow(it, nameOf) } ?: flowOf(null) }
    return combine(live, open) { session, sessions -> session?.copy(openCount = sessions.size.coerceAtLeast(1)) }
}

@OptIn(ExperimentalCoroutinesApi::class)
private fun follow(session: ActiveSession, nameOf: (String) -> String?): Flow<LiveSession> {
    val controller = session.controller
    return controller.state.map { it.phase }.distinctUntilChanged().flatMapLatest { phase ->
        val chats: Flow<AgentChatState?> = controller.agentChat?.state ?: flowOf(null)
        val terminals: Flow<TerminalsState?> = controller.terminals?.state ?: flowOf(null)
        combine(chats, terminals) { chat, shells ->
            val hostId = session.target.hostId
            LiveSession(phase, hostId, chat, shells, name = hostId?.let(nameOf))
        }
    }
}
