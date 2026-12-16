package pl.dmq.peering.feature.remote.dock

/**
 * The apps this phone has asked the Mac to open and not yet seen arrive, so a second tap during a slow network is not a
 * second request. An app has arrived once it is the one on screen; a request that is never answered stops counting after
 * [TIMEOUT_SECONDS], so a lost message cannot lock a button. Times are monotonic seconds.
 */
data class PendingLaunches(private val started: Map<String, Double> = emptyMap()) {
    fun begin(bundleIdentifier: String, now: Double): PendingLaunches = PendingLaunches(started + (bundleIdentifier to now))

    fun isPending(bundleIdentifier: String, shownApplication: String?, now: Double): Boolean {
        val began = started[bundleIdentifier] ?: return false
        return shownApplication != bundleIdentifier && now - began < TIMEOUT_SECONDS
    }

    /** Forgets what has timed out. The result differs from the receiver only when something was dropped. */
    fun pruned(now: Double): PendingLaunches = PendingLaunches(started.filterValues { now - it < TIMEOUT_SECONDS })

    val isEmpty: Boolean get() = started.isEmpty()

    companion object {
        const val TIMEOUT_SECONDS = 8.0
    }
}
