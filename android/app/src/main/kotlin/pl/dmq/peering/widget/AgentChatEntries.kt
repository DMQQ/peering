package pl.dmq.peering.widget

import pl.dmq.peering.session.agent.AgentActivity
import pl.dmq.peering.session.agent.AgentChatSession
import pl.dmq.peering.session.agent.isPaused
import pl.dmq.peering.wire.AgentSessionState

/** Maps the chats the phone holds to the plain values a widget and the chat notification need. */
object AgentChatEntries {
    /**
     * A stopped or exited chat is in History, and an idle one counts as finished only once this run has watched it
     * work: [seenBusy] carries that between calls.
     */
    fun from(hostId: String?, sessions: List<AgentChatSession>, nowSeconds: Long, seenBusy: MutableSet<String>): List<AgentChatEntry> =
        sessions.mapNotNull { session ->
            val tone = tone(session, seenBusy) ?: return@mapNotNull null
            val plan = AgentActivity.plan(session)
            AgentChatEntry(
                id = session.id,
                hostId = hostId,
                agentId = session.info.agentID,
                title = WidgetLimits.text(session.title),
                folder = WidgetLimits.text(session.info.directory.trimEnd('/').substringAfterLast('/')),
                tone = tone,
                updatedAtSeconds = nowSeconds,
                activity = AgentActivity.line(session)?.let(WidgetLimits::text),
                planDone = plan?.done ?: 0,
                planTotal = plan?.total ?: 0,
                planStepNumber = plan?.stepNumber,
                planStep = plan?.step?.let(WidgetLimits::text),
            )
        }

    private fun tone(session: AgentChatSession, seenBusy: MutableSet<String>): AgentChatTone? {
        if (session.isPaused) return null
        if (session.failure != null) return AgentChatTone.FAILED
        return when (session.state) {
            AgentSessionState.AWAITING_APPROVAL -> AgentChatTone.NEEDS_YOU.also { seenBusy += session.id }
            AgentSessionState.WORKING -> AgentChatTone.WORKING.also { seenBusy += session.id }
            AgentSessionState.FAILED -> AgentChatTone.FAILED
            AgentSessionState.IDLE -> AgentChatTone.FINISHED.takeIf { session.id in seenBusy }
            AgentSessionState.EXITED -> null
        }
    }
}
