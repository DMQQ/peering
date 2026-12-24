package pl.dmq.peering.session.screen.dock

/** The apps row: what the computer's Dock has pinned, in its order, then what is running that the Dock does not hold. */
object DockApplicationOrder {
    /**
     * A pinned app that is not installed any more is left out. [runningBundles] are apps running with no window, which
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
        val open = running + installed.filter { bundleIdentifier(it) in live }
        val byBundle = mutableMapOf<String, App>()
        (installed + open).forEach { app -> bundleIdentifier(app)?.let { byBundle[it] = app } }
        val shown = dock.filter(byBundle::containsKey).toMutableSet()
        val pinned = mutableListOf<DockApplicationRow<App>>()
        dock.forEach { id -> byBundle[id]?.let { pinned.add(DockApplicationRow<App>(it, bundleIdentifier(it) in live)) } }
        val others = open.filter { app -> bundleIdentifier(app)?.let(shown::add) ?: true }
        return pinned + others.map { DockApplicationRow<App>(it, true) }
    }

    /** The few the dock has room for: open apps first, then the rest, each by usage, the Dock's order breaking a tie. */
    fun <App> picks(
        from: List<DockApplicationRow<App>>,
        usage: Map<String, Int>,
        limit: Int,
        bundleIdentifier: (App) -> String?,
    ): List<DockApplicationRow<App>> {
        fun opened(row: DockApplicationRow<App>): Int = bundleIdentifier(row.app)?.let { usage[it] } ?: 0
        // sortedWith is stable, so equal rows keep the Dock's order.
        val ranked = from.sortedWith(
            compareByDescending<DockApplicationRow<App>> { it.isRunning }.thenByDescending { opened(it) },
        )
        return ranked.take(limit.coerceAtLeast(0))
    }
}
