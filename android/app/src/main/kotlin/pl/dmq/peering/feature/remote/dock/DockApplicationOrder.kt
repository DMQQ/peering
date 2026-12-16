package pl.dmq.peering.feature.remote.dock

import pl.dmq.peering.feature.sessionmode.ApplicationSections

/** One app in the phone's copy of the Dock. */
data class DockApplicationRow<App>(val app: App, val isRunning: Boolean)

/** The order of the apps row: what the Mac's Dock has pinned, in its order, then what is running that the Dock does not hold. */
object DockApplicationOrder {
    /**
     * A pinned app that is not installed any more is left out. [runningBundles] are the apps the Mac runs with no window, which
     * are not among [running] (those are capture sources) but which the Dock shows as open.
     */
    fun <App> rows(
        dock: List<String>,
        running: List<App>,
        installed: List<App>,
        runningBundles: Set<String> = emptySet(),
        bundleIdentifier: (App) -> String?,
    ): List<DockApplicationRow<App>> {
        val live = running.mapNotNull(bundleIdentifier).toSet() + runningBundles
        val openWithoutWindow = installed.filter { app -> bundleIdentifier(app)?.let(live::contains) == true }
        val sections = ApplicationSections.of(dock, running + openWithoutWindow, installed, bundleIdentifier)
        val pinned = sections.favourites.map { app -> DockApplicationRow(app, bundleIdentifier(app)?.let(live::contains) == true) }
        return pinned + sections.running.map { DockApplicationRow(it, true) }
    }

    /**
     * The few the dock has room for: what is open first, then the rest, each group by how often it was opened from this
     * phone (the Dock's own order breaks a tie). A row that fits everything is returned whole.
     */
    fun <App> picks(
        from: List<DockApplicationRow<App>>,
        usage: Map<String, Int>,
        limit: Int,
        bundleIdentifier: (App) -> String?,
    ): List<DockApplicationRow<App>> {
        fun opened(row: DockApplicationRow<App>): Int = bundleIdentifier(row.app)?.let { usage[it] } ?: 0
        val ranked = from.withIndex().sortedWith(
            compareByDescending<IndexedValue<DockApplicationRow<App>>> { it.value.isRunning }
                .thenByDescending { opened(it.value) }
                .thenBy { it.index },
        )
        return ranked.take(limit.coerceAtLeast(0)).map { it.value }
    }
}
