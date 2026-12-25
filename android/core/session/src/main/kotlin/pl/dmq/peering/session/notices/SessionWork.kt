package pl.dmq.peering.session.notices

import pl.dmq.peering.session.agent.AgentChatSession
import pl.dmq.peering.session.terminal.TerminalTab
import pl.dmq.peering.wire.AgentSessionState

/** What is running on the computer, for the session card: what waits on the person first. */
object SessionWork {
    private const val MAX = 4

    fun of(chats: List<AgentChatSession>, terminals: List<TerminalTab>): List<SessionCard.Work> {
        val work = chats.mapNotNull(::chat) + terminals.filter { it.isRunning }.map(::terminal)
        return work.sortedBy { if (it.state == SessionCard.WorkState.Waiting) 0 else 1 }.take(MAX)
    }

    private fun chat(session: AgentChatSession): SessionCard.Work? {
        val state = when (session.state) {
            AgentSessionState.AWAITING_APPROVAL -> SessionCard.WorkState.Waiting
            AgentSessionState.WORKING -> SessionCard.WorkState.Live
            AgentSessionState.FAILED -> SessionCard.WorkState.Failed
            AgentSessionState.IDLE, AgentSessionState.EXITED -> return null
        }
        val folder = session.info.directory.trimEnd('/').substringAfterLast('/').takeIf { it.isNotEmpty() }
        return SessionCard.Work(session.title, state, folder)
    }

    private fun terminal(tab: TerminalTab): SessionCard.Work {
        val state = when {
            tab.attention != null -> SessionCard.WorkState.Waiting
            tab.failure != null -> SessionCard.WorkState.Failed
            else -> SessionCard.WorkState.Live
        }
        return SessionCard.Work(tab.name, state)
    }
}
