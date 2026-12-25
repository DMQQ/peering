package pl.dmq.peering.session.agent

/** The opening message of a chat that stands in for one that cannot be reopened. */
object AgentRecap {
    private const val EXCHANGES = 3
    private const val EXCERPT_LENGTH = 400

    fun text(rows: List<TranscriptRow>): String? {
        val turns = mutableListOf<Pair<String, String?>>()
        for (row in rows) {
            when (row) {
                is TranscriptRow.User -> turns += row.text to null
                is TranscriptRow.AssistantText -> if (turns.isNotEmpty()) turns[turns.lastIndex] = turns.last().first to row.text
                else -> Unit
            }
        }
        if (turns.isEmpty()) return null
        val lines = mutableListOf("I am continuing a conversation that can no longer be reopened. This is where it left off.")
        for ((asked, answered) in turns.takeLast(EXCHANGES)) {
            lines += ""
            lines += "I asked: ${excerpt(asked)}"
            answered?.let { lines += "You answered: ${excerpt(it)}" }
        }
        lines += ""
        lines += "Please carry on from here."
        return lines.joinToString("\n")
    }

    private fun excerpt(text: String): String {
        val trimmed = text.trim()
        if (trimmed.length <= EXCERPT_LENGTH) return trimmed
        return trimmed.take(EXCERPT_LENGTH).trimEnd() + "…"
    }
}
