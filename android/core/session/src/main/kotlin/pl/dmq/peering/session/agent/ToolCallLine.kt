package pl.dmq.peering.session.agent

import pl.dmq.peering.wire.AgentToolCall

/** One short line that says what a tool call acts on, for places too small for a card: a widget row or a notification. */
object ToolCallLine {
    const val MAX_LENGTH = 56

    /** The command's first line, else the file's own name, else the tool's title. Null when the call names nothing. */
    fun of(call: AgentToolCall): String? {
        val firstLine = call.detail?.lineSequence()?.map { it.trim() }?.firstOrNull { it.isNotEmpty() }
        val file = call.filePath?.trimEnd('/')?.substringAfterLast('/')?.takeIf { it.isNotEmpty() }
        val text = (firstLine ?: file ?: call.title.trim()).takeIf { it.isNotEmpty() } ?: return null
        return if (text.length > MAX_LENGTH) text.take(MAX_LENGTH - 1).trimEnd() + "…" else text
    }
}
