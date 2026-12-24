package pl.dmq.peering.session.agent

/** A conversation the CLI will not reopen, so it can be read and no more. */
object AgentExpiry {
    const val MESSAGE = "Claude Code can no longer reopen this conversation. You can read it here."

    private const val RECENT = 4

    fun isExpired(rows: List<TranscriptRow>): Boolean =
        rows.takeLast(RECENT).any { it is TranscriptRow.Failure && it.message == MESSAGE }
}
