package pl.dmq.peering.session.connection

/**
 * Turns a silent control channel into a verdict. A connection can stop carrying without failing (a network handover), so the
 * picture freezes on its last frame and silence on the ping and pong is the only evidence. Every time is monotonic seconds.
 */
class ControlSilence(private val limitSeconds: Double = DEFAULT_LIMIT_SECONDS) {
    enum class Verdict {
        Healthy,

        /** The silence is real time but the app was frozen for it: no ping went out and no pong was read, so it says nothing about the network. */
        ResumedFromFreeze,
        Expired,
    }

    /**
     * Whether the link has been quiet long enough to say so. The baseline is the last reply, or the moment the session became
     * ready, or the moment a freeze ended if that is later.
     */
    fun isStalled(isReady: Boolean, readyAt: Double?, lastReplyAt: Double?, restartedAt: Double?, now: Double): Boolean {
        if (!isReady) return false
        val since = baseline(readyAt, lastReplyAt, restartedAt) ?: return false
        // The host starts its capture and encoder as the session opens, which can hold the first pong back past STALL_AFTER; a link that is truly dead still ends at the limit.
        val allowed = if (lastReplyAt == null && restartedAt == null) FIRST_ANSWER_GRACE_SECONDS else STALL_AFTER_SECONDS
        return now - since > allowed
    }

    fun judge(
        isReady: Boolean,
        readyAt: Double?,
        lastReplyAt: Double?,
        restartedAt: Double?,
        previousCheckAt: Double?,
        lastPictureAt: Double? = null,
        now: Double,
        moveUnderway: Boolean = false,
    ): Verdict {
        if (!isReady) return Verdict.Healthy
        val since = baseline(readyAt, lastReplyAt, restartedAt) ?: return Verdict.Healthy
        val quiet = now - since
        if (quiet <= limitSeconds) return Verdict.Healthy
        if (previousCheckAt != null && now - previousCheckAt > FREEZE_GAP_SECONDS) return Verdict.ResumedFromFreeze
        // Pongs queue behind a burst on the same connection while pictures keep arriving, and a move back to the relay is silent until it lands.
        if (quiet > CEILING_SECONDS) return Verdict.Expired
        if (moveUnderway) return Verdict.Healthy
        if (quiet <= PICTURE_CEILING_SECONDS && lastPictureAt != null && now - lastPictureAt <= PICTURE_EVIDENCE_SECONDS) return Verdict.Healthy
        return Verdict.Expired
    }

    private fun baseline(readyAt: Double?, lastReplyAt: Double?, restartedAt: Double?): Double? =
        listOfNotNull(lastReplyAt ?: readyAt, restartedAt).maxOrNull()

    companion object {
        /** A little over the window that only refuses to move the picture: this one ends the session. A QUIC session that loses its path is back within about three seconds. */
        const val DEFAULT_LIMIT_SECONDS = 6.0

        /** The check runs several times a second, so a longer gap since the last one means the process itself was not running. */
        const val FREEZE_GAP_SECONDS = 3.0

        /** How long the control channel may be quiet before the screen is said to be stale. Pings go every second. */
        const val STALL_AFTER_SECONDS = 1.5

        /** How long a session that has not been answered even once may stay quiet before it is called stale. */
        const val FIRST_ANSWER_GRACE_SECONDS = 4.0

        /** A moving picture hides a short pong delay, not a long one: past this the control channel is stuck and taps go nowhere. */
        const val STALL_DESPITE_PICTURES_SECONDS = 3.0

        /** Past this, no picture or move keeps a session whose control channel is silent: input and every reply ride that channel. */
        const val CEILING_SECONDS = 20.0

        /** Pictures arriving with no pong for this long is a stuck control channel, not a slow one. */
        const val PICTURE_CEILING_SECONDS = 8.0

        /** A picture this recent proves the host is still sending to this phone. */
        const val PICTURE_EVIDENCE_SECONDS = 3.0

        fun showsStall(routeAnswering: Boolean, quietFor: Double): Boolean =
            !routeAnswering || quietFor > STALL_DESPITE_PICTURES_SECONDS
    }
}
