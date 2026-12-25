package pl.dmq.peering.widget

import pl.dmq.peering.session.agent.AgentActivity
import pl.dmq.peering.session.agent.AgentChatSession
import pl.dmq.peering.session.agent.AgentStanding

/** Maps the chats the phone holds to the plain values a widget and the chat notification need. */
object AgentChatEntries {
    /** Lists the chats [AgentStanding] lists. */
    fun from(hostId: String?, sessions: List<AgentChatSession>, nowSeconds: Long, seenBusy: MutableSet<String>): List<AgentChatEntry> =
        sessions.mapNotNull { session ->
            val tone = AgentStanding.of(session, seenBusy)?.let(::tone) ?: return@mapNotNull null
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

    private fun tone(standing: AgentStanding): AgentChatTone = when (standing) {
        AgentStanding.NeedsYou -> AgentChatTone.NEEDS_YOU
        AgentStanding.Working -> AgentChatTone.WORKING
        AgentStanding.Failed -> AgentChatTone.FAILED
        AgentStanding.Finished -> AgentChatTone.FINISHED
    }
}
