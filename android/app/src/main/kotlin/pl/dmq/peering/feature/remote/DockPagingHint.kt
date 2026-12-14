package pl.dmq.peering.feature.remote

import pl.dmq.peering.session.ports.KeyValueStore

/** What tells a person the dock scrolls sideways: which edge has more pages behind it, and whether it has been shown to move yet. */
data class DockPagingHint(val hasPrevious: Boolean, val hasNext: Boolean) {
    companion object {
        /** [current] is the page at the leading edge. */
        fun of(pageCount: Int, current: Int): DockPagingHint =
            DockPagingHint(hasPrevious = current > 0, hasNext = current < pageCount - 1)

        /** Once per install, and only where there is a page to reveal and the person is still on the first. */
        fun shouldNudge(pageCount: Int, alreadyShown: Boolean, isOnFirstPage: Boolean): Boolean =
            pageCount > 1 && !alreadyShown && isOnFirstPage
    }
}

/** Whether the dock has moved once to show it scrolls, kept for the life of the install. */
class DockNudgeMemory(private val store: KeyValueStore) {
    fun wasShown(): Boolean = store.read(KEY) == "1"

    fun markShown() = store.write(KEY, "1")

    private companion object {
        const val KEY = "dock_nudge_shown"
    }
}
