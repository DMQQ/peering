package pl.dmq.peering.session.agent

/**
 * The newest rows, oldest first, taken until their text reaches [characters] or there are [limit] of them, and always the
 * newest one: what a small picture of the chat's end shows, without laying out rows that would be cut off above it.
 */
fun TranscriptState.recentRows(characters: Int, limit: Int): List<TranscriptRow> {
    var taken = 0
    var spent = 0
    for (row in rows.asReversed()) {
        if (taken >= limit || (taken > 0 && spent >= characters)) break
        spent += row.characterWeight()
        taken += 1
    }
    return rows.takeLast(taken)
}

/** About as many characters of reply as the row is tall. Rows that open on a tap count at their closed size. */
private fun TranscriptRow.characterWeight(): Int = when (this) {
    is TranscriptRow.User -> text.length
    is TranscriptRow.AssistantText -> text.length
    is TranscriptRow.Notice -> text.length
    is TranscriptRow.Failure -> message.length
    is TranscriptRow.TurnSummary -> 60
    is TranscriptRow.Thinking, is TranscriptRow.ToolCall, is TranscriptRow.Plan, is TranscriptRow.Subagent, is TranscriptRow.Approval -> 100
}
