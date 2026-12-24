package pl.dmq.peering.feature.stage

/** When a ready session with nothing arriving is said to be paused. The wait starts over whenever the answer is null. */
internal object PausedCardTimer {
    /** Not at once: every reconnect is ready a moment before its first picture, and the card would flash over each one. */
    private const val DELAY_MS = 4_000L

    fun delayMs(sessionReady: Boolean, hasPicture: Boolean, reconnecting: Boolean): Long? =
        DELAY_MS.takeIf { sessionReady && !hasPicture && !reconnecting }
}
