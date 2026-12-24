package pl.dmq.peering.session.screen.layout

/**
 * The apps this phone has asked the computer to open and not yet seen arrive, so a second tap during a slow network is
 * not a second request. A request never answered stops counting after [TIMEOUT_MS], so a lost message cannot lock a
 * button. Immutable: each change returns a new value, which is what makes a view showing a spinner look again.
 */
data class PendingLaunches(
    private val started: Map<String, Long> = emptyMap(),
    private val shownAtStart: Map<String, String> = emptyMap(),
    private val adopted: Map<String, String> = emptyMap(),
) {
    fun begin(bundleIdentifier: String, nowMs: Long, showing: String? = null) = copy(
        started = started + (bundleIdentifier to nowMs),
        shownAtStart = if (showing == null) shownAtStart - bundleIdentifier else shownAtStart + (bundleIdentifier to showing),
    )

    /**
     * Over when the app is the one shown, or when the picture has become another source than the one on screen at the
     * ask: the computer's list of apps lags a switch by seconds.
     */
    fun isPending(bundleIdentifier: String, shownApplication: String?, shownSourceId: String? = null, nowMs: Long): Boolean {
        val began = started[bundleIdentifier] ?: return false
        if (shownApplication == bundleIdentifier) return false
        val before = shownAtStart[bundleIdentifier]
        if (shownSourceId != null && before != null && shownSourceId != before) return false
        return isWaiting(began, nowMs)
    }

    /** Records that the latest ask was answered with this source. Kept past the wait. */
    fun adopt(sourceId: String, nowMs: Long): PendingLaunches {
        val latest = started.filterValues { isWaiting(it, nowMs) }.maxByOrNull { it.value }?.key
        return copy(adopted = if (latest == null) adopted - sourceId else adopted + (sourceId to latest))
    }

    fun bundleIdentifier(sourceId: String): String? = adopted[sourceId]

    fun hasPending(nowMs: Long): Boolean = started.values.any { isWaiting(it, nowMs) }

    fun prune(nowMs: Long): PendingLaunches {
        val waiting = started.filterValues { isWaiting(it, nowMs) }
        return copy(started = waiting, shownAtStart = shownAtStart.filterKeys { it in waiting })
    }

    private fun isWaiting(beganMs: Long, nowMs: Long) = nowMs - beganMs < TIMEOUT_MS

    companion object {
        const val TIMEOUT_MS = 8_000L
    }
}
