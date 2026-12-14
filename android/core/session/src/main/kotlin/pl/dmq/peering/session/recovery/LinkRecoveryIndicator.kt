package pl.dmq.peering.session.recovery

/**
 * Whether the session shows that it is reconnecting, and what it says while it does. It goes up at the first stall or redial
 * and comes down only once the host has answered since and the link has stayed healthy for a moment, so a move onto the
 * relay reads as one reconnect rather than a pill that comes and goes. Times are monotonic seconds.
 */
class LinkRecoveryIndicator {
    sealed interface Stage {
        /** The local network went quiet and the session is being moved onto the relay. */
        data object MovingToRelay : Stage

        /** The connection is up but the host has not answered yet. */
        data object WaitingForHost : Stage

        /** The session ended and a new one is being dialled. */
        data class Redialling(val attempt: Int, val overRelay: Boolean?) : Stage
    }

    class Signals(
        val isReady: Boolean,
        val isStalled: Boolean,
        val isBeingPutBack: Boolean,
        val canMoveToRelay: Boolean,
        val attempt: Int,
        val overRelay: Boolean?,
        val lastAnswerAt: Double?,
        /** Pictures delivered so far, for judging whether one has arrived since the indicator went up; null when that is not known. */
        val framesDelivered: Long? = null,
    )

    var stage: Stage? = null
        private set
    private var framesAtRaise: Long? = null
    private var raisedAt: Double? = null
    private var healthySince: Double? = null

    /** Returns when to call again to let the indicator come down, or null when nothing is pending. */
    fun update(signals: Signals, now: Double): Double? {
        if (signals.isBeingPutBack) {
            raise(Stage.Redialling(signals.attempt, signals.overRelay), signals, now)
            return null
        }
        if (signals.isReady && signals.isStalled) {
            raise(if (signals.canMoveToRelay) Stage.MovingToRelay else Stage.WaitingForHost, signals, now)
            return null
        }
        val raised = raisedAt
        if (stage == null || raised == null) return null
        // Neither ready nor coming back: the session ended, and the failure screen speaks for it.
        if (!signals.isReady) {
            clear()
            return null
        }
        // A picture alone is not recovery: a keyframe queued before the move can arrive while the host answers nothing.
        val answer = signals.lastAnswerAt
        if (answer == null || answer <= raised) {
            healthySince = null
            if (stage !is Stage.Redialling) stage = Stage.WaitingForHost
            return null
        }
        val since = healthySince ?: now
        healthySince = since
        if (now - since < HEALTHY_HOLD_SECONDS) return since + HEALTHY_HOLD_SECONDS
        // An answer with no picture behind it is not recovery either: a move answered pings while the picture stayed dead.
        val pictureBack = pictureReturned(signals.framesDelivered, framesAtRaise)
        if (!pictureBack && now - since < PICTURE_WAIT_SECONDS) return since + PICTURE_WAIT_SECONDS
        clear()
        return null
    }

    /** Unknown counts on either side read as a picture having returned, so a caller that cannot count pictures is not held. */
    private fun pictureReturned(now: Long?, atRaise: Long?): Boolean = now == null || atRaise == null || now > atRaise

    private fun raise(next: Stage, signals: Signals, now: Double) {
        if (stage == null) {
            raisedAt = now
            framesAtRaise = signals.framesDelivered
        }
        stage = next
        healthySince = null
    }

    private fun clear() {
        stage = null
        raisedAt = null
        framesAtRaise = null
        healthySince = null
    }

    companion object {
        /** Pongs come every second, so this is long enough to see the stall come back and short enough not to hold a working picture behind a card. */
        const val HEALTHY_HOLD_SECONDS = 0.6

        /** How long a link that answers but shows no picture is waited on before the indicator comes down anyway: a still screen sends nothing until it is asked. */
        const val PICTURE_WAIT_SECONDS = 4.0
    }
}
