package pl.dmq.peering.session.path

/** When the attempt at a direct path knocks, asks the relay where the computer is, and gives up. Times are monotonic seconds. */
internal class DirectPathSchedule(private var startedAt: Double) {
    private var attempt = 0

    /** More often while the relay has not yet said where the computer is. */
    fun asksRelayForPeerAddress(knowsPeer: Boolean): Boolean =
        attempt % (if (knowsPeer) REDISCOVER_EVERY else REDISCOVER_EVERY_WHILE_UNKNOWN) == 0

    fun probeSent() {
        attempt += 1
    }

    val intervalToNextProbe: Double get() = if (attempt <= FAST_ATTEMPTS) FAST_INTERVAL else SLOW_INTERVAL

    fun verdictIsDue(now: Double): Boolean = now - startedAt >= VERDICT_AFTER

    /** A newly learnt address gets the fast rounds. The verdict's clock keeps running. */
    fun hurry() {
        attempt = 1
    }

    fun restart(now: Double) {
        attempt = 0
        startedAt = now
    }

    companion object {
        const val FAST_ATTEMPTS = 12
        const val FAST_INTERVAL = 0.25
        const val SLOW_INTERVAL = 2.0
        private const val REDISCOVER_EVERY = 12
        private const val REDISCOVER_EVERY_WHILE_UNKNOWN = 4
        private const val VERDICT_AFTER = 8.0
    }
}
