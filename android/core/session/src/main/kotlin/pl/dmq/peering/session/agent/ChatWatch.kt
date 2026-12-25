package pl.dmq.peering.session.agent

/** Leaving a chat to watch the computer's screen, and coming back to it. */
object ChatWatch {
    /** Offered once a turn has ended with something the agent said in it, not while it works or before it has replied. */
    fun isOffered(idle: Boolean, rows: List<TranscriptRow>): Boolean =
        idle && rows.asReversed().asSequence().takeWhile { it !is TranscriptRow.User }.any { it is TranscriptRow.AssistantText }
}
