package pl.dmq.peering.session.video

import pl.dmq.peering.session.connection.ControlSilence

/**
 * Waits for a ready session's stream description and asks the host again while it is missing. What is missing decides how long.
 *
 * Pictures arriving with no description means it was lost on the way: the host sends it once, on the picture's lane, which over
 * QUIC is a datagram, and without it every frame is dropped for want of a decoder. Two quick asks, then a redial.
 *
 * Nothing arriving at all means the host is connected and has not begun its stream. A computer slow to start its capture was
 * redialled at twelve seconds, and each redial made it start over, in a loop. So the wait is long and the asks few.
 */
class VideoConfigWatch {
    private var sinceSeconds: Double? = null
    private var lastLookAtSeconds: Double? = null
    private var lastAskAtSeconds: Double? = null
    private var asks = 0
    private var sawPictures = false
    private var hasEnded = false

    /**
     * [nowSeconds] is monotonic. [picturesArrive] says pictures have reached this session with no description to decode them by.
     * [applies] is false while the picture is paused or the phone is away.
     */
    fun advance(nowSeconds: Double, hasConfig: Boolean, picturesArrive: Boolean, applies: Boolean): Step {
        if (!applies || hasConfig) {
            reset()
            return Step.Wait
        }
        // A longer gap between looks than the watch ever leaves is the app not running, which the host holds the picture back from.
        if (lastLookAtSeconds?.let { nowSeconds - it > ControlSilence.FREEZE_GAP_SECONDS } == true) reset()
        if (picturesArrive != sawPictures) reset()
        sawPictures = picturesArrive
        lastLookAtSeconds = nowSeconds
        if (hasEnded) return Step.Wait
        val since = sinceSeconds ?: nowSeconds.also { sinceSeconds = it }
        return if (picturesArrive) stepForLostDescription(nowSeconds, since) else stepForUnstartedStream(nowSeconds, since)
    }

    private fun stepForLostDescription(now: Double, since: Double): Step {
        val sinceLast = now - (lastAskAtSeconds ?: since)
        if (asks < ASKS_ALLOWED) return if (sinceLast >= WAIT_BEFORE_ASKING_SECONDS) ask(now) else Step.Wait
        if (sinceLast < WAIT_BEFORE_REDIALLING_SECONDS) return Step.Wait
        hasEnded = true
        return Step.Redial
    }

    private fun stepForUnstartedStream(now: Double, since: Double): Step {
        if (now - since >= PATIENCE_SECONDS) {
            hasEnded = true
            return Step.GiveUp
        }
        // Each ask is given twice as long as the one before: at 3, 9 and 21 s, so the last has 24 s to be answered.
        return if (now - (lastAskAtSeconds ?: since) >= WAIT_BEFORE_ASKING_SECONDS * (1 shl asks)) ask(now) else Step.Wait
    }

    private fun ask(now: Double): Step {
        asks += 1
        lastAskAtSeconds = now
        return Step.Ask
    }

    private fun reset() {
        sinceSeconds = null
        lastLookAtSeconds = null
        lastAskAtSeconds = null
        asks = 0
        sawPictures = false
        hasEnded = false
    }

    enum class Step {
        Wait,
        Ask,

        /** The description was lost and asking did not bring it: a new connection is the next thing to try. */
        Redial,

        /** The host answered for the whole of [PATIENCE_SECONDS] and never began its stream. */
        GiveUp,
    }

    companion object {
        /** Not shorter: a host answers an ask by restarting its capture, and a shorter wait cut short the answer to the one before. */
        const val WAIT_BEFORE_ASKING_SECONDS = 3.0

        /** For a description lost on the way. */
        const val ASKS_ALLOWED = 2

        /** A host whose network queue answers while its app is stuck held a phone on "no video" for most of a minute. */
        const val WAIT_BEFORE_REDIALLING_SECONDS = 6.0

        /** How long a host that answers but has sent nothing is waited for. */
        const val PATIENCE_SECONDS = 45.0
    }
}
