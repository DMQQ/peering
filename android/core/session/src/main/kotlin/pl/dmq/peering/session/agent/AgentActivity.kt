package pl.dmq.peering.session.agent

import pl.dmq.peering.wire.AgentPlanStepStatus
import pl.dmq.peering.wire.AgentSessionState
import pl.dmq.peering.wire.AgentToolCall

/** How far through its own plan a chat is. [stepNumber] is one-based and names the step being worked on, else the next. */
data class AgentPlanProgress(val done: Int, val total: Int, val stepNumber: Int?, val step: String?)

/** What a chat is doing right now, read off its transcript in the words iOS uses, so a widget can say it without opening the chat. */
object AgentActivity {
    private const val WAITING_PREFIX = "Waiting to "
    private const val MAX_OBJECT = 56
    private const val RECENT_ROWS = 40

    /** A short present-tense line while a turn runs or waits, null otherwise. */
    fun line(session: AgentChatSession): String? = when (session.state) {
        AgentSessionState.AWAITING_APPROVAL ->
            pendingApprovals(session.transcript.rows).firstOrNull()?.call?.let { WAITING_PREFIX + lowercasedFirst(describe(it)) }
        AgentSessionState.WORKING -> working(session.transcript.rows)
        else -> null
    }

    /** The thing to approve, out of a waiting chat's [line]. */
    fun ask(line: String?): String? = line?.takeIf { it.isNotEmpty() }
        ?.removePrefix(WAITING_PREFIX)
        ?.replaceFirstChar { it.uppercaseChar() }

    /** The newest plan any to-do tool wrote: each call restates the whole list. */
    fun plan(session: AgentChatSession): AgentPlanProgress? {
        val steps = (session.transcript.rows.lastOrNull { it is TranscriptRow.Plan } as? TranscriptRow.Plan)?.steps ?: return null
        val current = steps.indexOfFirst { it.status == AgentPlanStepStatus.IN_PROGRESS }.takeIf { it >= 0 }
            ?: steps.indexOfFirst { it.status == AgentPlanStepStatus.PENDING }.takeIf { it >= 0 }
        return AgentPlanProgress(
            done = steps.count { it.status == AgentPlanStepStatus.COMPLETED },
            total = steps.size,
            stepNumber = current?.let { it + 1 },
            step = current?.let { steps[it].text },
        )
    }

    private fun working(rows: List<TranscriptRow>): String {
        for (row in rows.takeLast(RECENT_ROWS).asReversed()) {
            when (row) {
                is TranscriptRow.ToolCall -> if (row.status == ToolStatus.Running) return describe(row.call)
                is TranscriptRow.AssistantText -> return "Writing a reply"
                is TranscriptRow.User, is TranscriptRow.Thinking -> return "Thinking"
                else -> Unit
            }
        }
        return "Thinking"
    }

    private fun describe(call: AgentToolCall): String {
        val detail = call.detail?.lineSequence()?.firstOrNull { it.isNotEmpty() }?.trim()
        val file = (call.filePath ?: detail)?.trimEnd('/')?.substringAfterLast('/')
        return when (call.name.lowercase()) {
            "bash", "command", "command_execution", "shell" -> phrase("Running", detail ?: "a command")
            "read" -> phrase("Reading", file)
            "write", "edit", "multiedit", "notebookedit", "patch", "apply_patch", "file_change" -> phrase("Editing", file)
            "grep", "glob", "list", "web_search", "websearch" -> phrase("Searching", detail)
            "webfetch" -> phrase("Fetching", detail)
            "task", "agent" -> phrase("Delegating", detail)
            "todowrite", "todoread", "todo_list" -> "Updating the plan"
            else -> phrase(call.title, detail)
        }
    }

    private fun phrase(verb: String, objectName: String?): String {
        if (objectName.isNullOrEmpty()) return verb
        val shortened = if (objectName.length > MAX_OBJECT) objectName.take(MAX_OBJECT - 1) + "…" else objectName
        return "$verb $shortened"
    }

    private fun lowercasedFirst(text: String) = text.replaceFirstChar { it.lowercaseChar() }
}
