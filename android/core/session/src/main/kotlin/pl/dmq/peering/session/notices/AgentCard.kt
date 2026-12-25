package pl.dmq.peering.session.notices

import pl.dmq.peering.session.agent.AgentActivity
import pl.dmq.peering.session.agent.AgentChatSession
import pl.dmq.peering.session.agent.AgentPlanProgress
import pl.dmq.peering.session.agent.AgentStanding

/** The one notification for all the chats: the one that matters most, and how many others are busy beside it. */
data class AgentCard(
    val chatId: String,
    val hostId: String?,
    val title: String,
    val standing: AgentStanding,
    /** What a busy chat is doing, or waiting to do. */
    val activity: String?,
    val others: Int,
    /** The unfinished plan; null while a question waits, which the plan beside would only bury. */
    val plan: AgentPlanProgress?,
) {
    /** The thing to approve. */
    val ask: String? get() = if (standing == AgentStanding.NeedsYou) AgentActivity.ask(activity) else null
}

/** Picks the card: the chat waiting on the person, else a busy one, else a failed or finished one. */
class AgentCardTracker {
    private val seenBusy = mutableSetOf<String>()

    fun next(chats: List<AgentChatSession>, hostId: String?): AgentCard? {
        val listed = chats.mapNotNull { chat -> AgentStanding.of(chat, seenBusy)?.let { chat to it } }
        val (chat, standing) = listed.minByOrNull { it.second.ordinal } ?: return null
        val busy = listed.count { it.second == AgentStanding.NeedsYou || it.second == AgentStanding.Working }
        val plan = AgentActivity.plan(chat)?.takeIf { it.done < it.total && standing != AgentStanding.NeedsYou }
        return AgentCard(chat.id, hostId, chat.title, standing, AgentActivity.line(chat), (busy - 1).coerceAtLeast(0), plan)
    }
}
