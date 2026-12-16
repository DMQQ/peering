package pl.dmq.peering.widget

import pl.dmq.peering.session.agent.AgentChatSession
import pl.dmq.peering.session.agent.ToolCallLine
import pl.dmq.peering.session.agent.TranscriptRow
import pl.dmq.peering.session.agent.ToolStatus
import pl.dmq.peering.session.agent.pendingApprovals
import pl.dmq.peering.wire.AgentPlanStepStatus
import pl.dmq.peering.wire.AgentToolCall

/** The one short line the widgets and the progress notification say about what a chat is doing, read off its transcript. */
internal object AgentActivityText {
    /** What the first open approval asks to run: its command, or the file it would change. Null when nothing is asked. */
    fun ask(session: AgentChatSession): String? = pendingApprovals(session.transcript.rows).firstOrNull()?.call?.let(::describe)

    /** What the tool still running is acting on, newest first. Null when no tool is running. */
    fun running(session: AgentChatSession): String? = session.transcript.rows.lastOrNull {
        it is TranscriptRow.ToolCall && it.status == ToolStatus.Running
    }?.let { describe((it as TranscriptRow.ToolCall).call) }

    fun describe(call: AgentToolCall): String? = ToolCallLine.of(call)

    /** Steps done and steps in all, from the newest plan the agent wrote (each write restates the whole list); 0 and 0 when it wrote none. */
    fun plan(session: AgentChatSession): Pair<Int, Int> {
        val steps = session.transcript.rows.lastOrNull { it is TranscriptRow.Plan }?.let { (it as TranscriptRow.Plan).steps }.orEmpty()
        return steps.count { it.status == AgentPlanStepStatus.COMPLETED } to steps.size
    }
}
