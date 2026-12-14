package pl.dmq.peering.session.video

/**
 * Asks the host to describe the stream again when a ready session has had no description. The host sends it once on the
 * picture's lane, which over QUIC is a datagram: lost, every frame after it is dropped for want of a decoder and the
 * screen stays on "no video" for good, while the frames themselves keep the picture watch satisfied.
 */
class VideoConfigWatch {
    private var lastAskAtSeconds: Double? = null
    private var asks = 0
    private var hasRedialled = false

    /** All times are monotonic seconds. [applies] is false while the picture is paused, the phone is away or the session is not ready. */
    fun advance(nowSeconds: Double, readyAtSeconds: Double?, hasConfig: Boolean, applies: Boolean): Step {
        if (!applies || hasConfig || readyAtSeconds == null) {
            if (hasConfig) reset()
            return Step.Wait
        }
        val sinceLast = nowSeconds - (lastAskAtSeconds ?: readyAtSeconds)
        if (asks < ASKS_ALLOWED) {
            if (sinceLast < WAIT_BEFORE_ASKING_SECONDS) return Step.Wait
            asks += 1
            lastAskAtSeconds = nowSeconds
            return Step.Ask
        }
        if (hasRedialled || sinceLast < WAIT_BEFORE_REDIALLING_SECONDS) return Step.Wait
        hasRedialled = true
        return Step.Redial
    }

    fun reset() {
        lastAskAtSeconds = null
        asks = 0
        hasRedialled = false
    }

    enum class Step { Wait, Ask, Redial }

    companion object {
        /** Not shorter: the host answers an ask by restarting its capture, which over a mobile link took longer than 1.5 s, so each ask cut short the answer to the one before. */
        const val WAIT_BEFORE_ASKING_SECONDS = 3.0
        const val ASKS_ALLOWED = 2

        /** After the last ask goes unanswered this long the host is not going to describe it: a host whose network queue answers while its app is stuck held a phone on "no video" for most of a minute. */
        const val WAIT_BEFORE_REDIALLING_SECONDS = 6.0
    }
}
