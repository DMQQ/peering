package pl.dmq.peering.session.screen.notice

/** A session that is up but sends no picture: the frame left on screen is stale, and a touch would land somewhere else. */
object PausedStream {
    /** Not at once: every session is ready a moment before its first picture. */
    const val DELAY_MILLIS = 4_000L

    fun isDue(ready: Boolean, reconnecting: Boolean, streaming: Boolean): Boolean = ready && !reconnecting && !streaming
}
