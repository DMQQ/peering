package pl.dmq.peering.session.screen.search

import pl.dmq.peering.session.screen.layout.PendingLaunches

/** What a pick from search is waiting on, for the "Opening" note over the picture. */
sealed interface SearchOpening {
    data class Source(val sourceId: String) : SearchOpening

    data class Application(val bundleIdentifier: String) : SearchOpening

    fun isOver(shownSourceId: String?, launchPending: Boolean, elapsedMs: Long): Boolean {
        if (elapsedMs < SHORTEST_MS) return false
        if (elapsedMs >= PendingLaunches.TIMEOUT_MS) return true
        return when (this) {
            is Source -> shownSourceId == sourceId
            is Application -> !launchPending
        }
    }

    private companion object {
        const val SHORTEST_MS = 500L
    }
}
