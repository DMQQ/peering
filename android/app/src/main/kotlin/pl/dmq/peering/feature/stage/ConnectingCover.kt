package pl.dmq.peering.feature.stage

/** The timing rules of the connecting stage: how long it stays at least, when it says the attempt is slow, and which step it is on. */
internal object ConnectingCover {
    /** The stage stays this long even when the picture is already there, so it can be read and the screen under it has loaded. */
    const val FLOOR_MS = 1_500L

    const val SLOW_AFTER_MS = 12_000L

    /** A return to the app that is connected again within this needs no cover: the last picture is still up. */
    const val RETURN_GRACE_MS = 450L

    /** From the moment the session is up until the live picture takes over. */
    const val FINISH_MS = 850L

    /** Where the connection has got: nothing yet, the Mac reached and a picture awaited, or the first picture here. */
    enum class Reached { NOTHING, MAC, PICTURE }

    fun reached(sessionReady: Boolean, pictureArrived: Boolean): Reached = when {
        !sessionReady -> Reached.NOTHING
        pictureArrived -> Reached.PICTURE
        else -> Reached.MAC
    }

    /** The step list's position: 0 reaching the Mac, 1 securing, 2 waiting for the picture, 3 all done. */
    fun step(reached: Reached, handshaking: Boolean, finishing: Boolean): Int = when {
        finishing -> 3
        reached != Reached.NOTHING -> 2
        handshaking -> 1
        else -> 0
    }

    /** How long to wait before the finish may begin: the first picture is here and the floor has passed. Null while no picture has arrived. */
    fun finishDelayMs(reached: Reached, elapsedMs: Long): Long? =
        if (reached == Reached.PICTURE) (FLOOR_MS - elapsedMs).coerceAtLeast(0L) else null

    fun isSlow(elapsedMs: Long): Boolean = elapsedMs >= SLOW_AFTER_MS

    /** The way out is there from the first second, and goes only when the attempt has failed (it has its own Dismiss) or the connect is finishing. */
    fun offersDisconnect(failed: Boolean, finishing: Boolean): Boolean = !failed && !finishing
}
