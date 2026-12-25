package pl.dmq.peering.session.connection

/** How long a move of the session onto another path may go unanswered before the session is replaced. Times are monotonic seconds. */
object CarryOverPolicy {
    /** How long a move may take before the silence it causes is judged as the computer's again. */
    const val MOVE_WINDOW_SECONDS = 6.0

    /**
     * From the moment the moved path validates, when a ping goes at once: several relay round trips with no reply is a move the
     * host did not follow, and a fresh dial beats waiting out the silence limit.
     */
    const val ANSWER_AFTER_MOVE_SECONDS = 1.2

    /**
     * The same wait after a move from the relay onto a direct path, a little longer because the first ping can be lost in the
     * switch and a mobile round trip is slow. A host that stopped answering the control channel after such a move while its
     * route kept answering held the phone for the whole picture ceiling.
     */
    const val ANSWER_AFTER_DIRECT_MOVE_SECONDS = 2.0

    fun answerWindowSeconds(ontoDirectPath: Boolean): Double =
        if (ontoDirectPath) ANSWER_AFTER_DIRECT_MOVE_SECONDS else ANSWER_AFTER_MOVE_SECONDS

    /**
     * Whether a move reached its new path but the host has not answered since, for long enough to give up and redial. Only a
     * reply counts: a keyframe queued before the move can still arrive while its pongs never do, and such a session takes no
     * input either. The wait runs from [restartedAt] when that is later: time the app spent frozen is not the host's silence.
     */
    fun moveWentUnanswered(
        movedAt: Double?,
        restartedAt: Double?,
        lastReplyAt: Double?,
        now: Double,
        windowSeconds: Double = ANSWER_AFTER_MOVE_SECONDS,
    ): Boolean {
        if (movedAt == null || (lastReplyAt ?: 0.0) >= movedAt) return false
        return now - maxOf(movedAt, restartedAt ?: movedAt) >= windowSeconds
    }
}
