package pl.dmq.peering.feature.agents

import pl.dmq.peering.session.agent.AgentChatState
import pl.dmq.peering.session.agent.AgentTabOrder
import pl.dmq.peering.session.agent.TranscriptRow
import pl.dmq.peering.session.agent.recentRows
import pl.dmq.peering.wire.AgentSessionState

enum class MiniatureKind { USER, REPLY, TOOL, NOTICE, FAILURE }

/** One row of a chat's end as a card in the switcher shows it: plain text, a few lines at most. */
data class MiniatureLine(val kind: MiniatureKind, val text: String)

/** One open chat as the switcher grid draws it. */
data class SwitcherCard(
    val id: String,
    val title: String,
    val state: AgentSessionState,
    val selected: Boolean,
    val lines: List<MiniatureLine>,
) {
    val waitsOnYou: Boolean get() = state == AgentSessionState.AWAITING_APPROVAL

    companion object {
        /** About twice what a card shows, so a row taller than its text suggests still leaves the top filled. */
        const val RECENT_CHARACTERS = 900
        const val RECENT_ROWS = 10

        /** The open chats in the order a person put them in, each with the end of its conversation. */
        fun of(chats: AgentChatState, order: List<String>): List<SwitcherCard> {
            val byID = chats.sessions.associateBy { it.id }
            return AgentTabOrder.applied(order, chats.sessions.map { it.id }).mapNotNull { id ->
                byID[id]?.let { session ->
                    SwitcherCard(
                        id = id,
                        title = session.title,
                        state = session.state,
                        selected = id == chats.selectedSessionID,
                        lines = session.transcript.recentRows(RECENT_CHARACTERS, RECENT_ROWS).miniatureLines(),
                    )
                }
            }
        }
    }
}

private const val LINE_LIMIT = 240

/** Rows that read as a line of text; plans, sub-agents and turn summaries have nothing a thumbnail can say. */
fun List<TranscriptRow>.miniatureLines(): List<MiniatureLine> = mapNotNull { row ->
    when (row) {
        is TranscriptRow.User -> line(MiniatureKind.USER, row.text)
        is TranscriptRow.AssistantText -> line(MiniatureKind.REPLY, row.text)
        is TranscriptRow.ToolCall -> line(MiniatureKind.TOOL, row.call.title.ifBlank { row.call.name })
        is TranscriptRow.Approval -> line(MiniatureKind.TOOL, row.call.title.ifBlank { row.call.name })
        is TranscriptRow.Notice -> line(MiniatureKind.NOTICE, row.text)
        is TranscriptRow.Failure -> line(MiniatureKind.FAILURE, row.message)
        is TranscriptRow.Thinking, is TranscriptRow.Plan, is TranscriptRow.Subagent, is TranscriptRow.TurnSummary -> null
    }
}

private fun line(kind: MiniatureKind, text: String): MiniatureLine? {
    val plain = text
        .replace("```", "")
        .replace("`", "")
        .replace("**", "")
        .replace("#", "")
        .split(Regex("\\s+"))
        .filter { it.isNotEmpty() }
        .joinToString(" ")
    return if (plain.isEmpty()) null else MiniatureLine(kind, plain.take(LINE_LIMIT))
}
