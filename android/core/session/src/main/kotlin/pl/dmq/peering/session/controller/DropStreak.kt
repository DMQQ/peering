package pl.dmq.peering.session.controller

/** How long a link that reached Ready ran, and for how long of that pictures kept arriving. */
internal data class LinkRun(val seconds: Double, val pictureSeconds: Double)

/**
 * Counts sessions that ended the same bad way in a row, so a connection that comes up and dies again and again stops being put
 * back on its own: a link that reaches Ready starts the reconnect ladder over, so the ladder alone never ends such a loop.
 */
internal class DropStreak {
    enum class Verdict { Retry, Stop }

    private var count = 0

    fun linkLost(how: LostLink, run: LinkRun): Verdict {
        if (how == LostLink.LeftForAnotherPath) return Verdict.Retry
        if (how != LostLink.Silent || run.seconds >= STABLE_RUN_SECONDS || run.pictureSeconds >= STABLE_PICTURE_SECONDS) {
            count = 0
            return Verdict.Retry
        }
        count += 1
        return if (count >= LIMIT) Verdict.Stop else Verdict.Retry
    }

    private companion object {
        /** One drop is weather and two can be a roam, three is a pattern. */
        const val LIMIT = 3

        /** A session that ran this long was working, whatever ended it. */
        const val STABLE_RUN_SECONDS = 120.0

        /** Or one that kept a picture arriving for this long. */
        const val STABLE_PICTURE_SECONDS = 60.0
    }
}
