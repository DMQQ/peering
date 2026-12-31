package pl.dmq.peering.session.connection

/**
 * The wait for the computer's first reply after the connection changed path. A second move before the reply restarts the wait
 * by the new path's figure: judged by the relay's 1.2 s after it had already moved on, a working session was ended.
 */
data class MoveWatch(
    /** When the run of moves still unanswered began: a reply since then answers all of them. */
    val beganAt: Double? = null,
    val movedAt: Double? = null,
    val isOnRelay: Boolean = false,
) {
    fun isAwaitingReply(lastReplyAt: Double?): Boolean = beganAt?.let { (lastReplyAt ?: 0.0) < it } == true

    /**
     * [arms] says the computer has this move to answer; one it need not answer still restarts a wait already running. [began]
     * is when the move was started, for one whose path took a while to validate.
     */
    fun moved(ontoRelay: Boolean, arms: Boolean, lastReplyAt: Double?, now: Double, began: Double? = null): MoveWatch {
        val awaiting = isAwaitingReply(lastReplyAt)
        if (!arms && !awaiting) return this
        return MoveWatch(beganAt = if (awaiting) beganAt else began ?: now, movedAt = now, isOnRelay = ontoRelay)
    }

    fun wentUnanswered(restartedAt: Double?, lastReplyAt: Double?, evidence: PathEvidence, now: Double): Boolean =
        CarryOverPolicy.moveWentUnanswered(
            movedAt, restartedAt, lastReplyAt, now,
            floorSeconds = if (isOnRelay) CarryOverPolicy.ANSWER_AFTER_MOVE_SECONDS else CarryOverPolicy.ANSWER_AFTER_DIRECT_MOVE_SECONDS,
            beganAt, evidence,
        )
}
