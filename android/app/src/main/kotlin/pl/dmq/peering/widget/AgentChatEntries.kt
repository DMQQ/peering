package pl.dmq.peering.widget

import pl.dmq.peering.session.agent.AgentChatSession
import pl.dmq.peering.wire.AgentSessionState

/** Maps the chats the phone holds to the plain values the widget needs. */
object AgentChatEntries {
    fun from(hostId: String?, sessions: List<AgentChatSession>, nowSeconds: Long): List<AgentChatEntry> = sessions.map { session ->
        val tone = tone(session)
        val (planDone, planTotal) = AgentActivityText.plan(session)
        AgentChatEntry(
            id = session.id,
            hostId = hostId,
            title = WidgetLimits.text(session.info.title),
            folder = WidgetLimits.text(session.info.directory.trimEnd('/').substringAfterLast('/')),
            tone = tone,
            updatedAtSeconds = nowSeconds,
            activity = activity(session, tone)?.let(WidgetLimits::text),
            planDone = planDone,
            planTotal = planTotal,
        )
    }

    private fun activity(session: AgentChatSession, tone: AgentChatTone): String? = when (tone) {
        AgentChatTone.NEEDS_YOU -> AgentActivityText.ask(session)
        AgentChatTone.WORKING -> AgentActivityText.running(session)
        else -> null
    }

    private fun tone(session: AgentChatSession): AgentChatTone = when {
        session.failure != null -> AgentChatTone.FAILED
        else -> when (session.state) {
            AgentSessionState.AWAITING_APPROVAL -> AgentChatTone.NEEDS_YOU
            AgentSessionState.WORKING -> AgentChatTone.WORKING
            AgentSessionState.FAILED -> AgentChatTone.FAILED
            AgentSessionState.IDLE, AgentSessionState.EXITED -> AgentChatTone.FINISHED
        }
    }
}
