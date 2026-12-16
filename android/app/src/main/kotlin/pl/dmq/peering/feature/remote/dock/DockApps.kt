package pl.dmq.peering.feature.remote.dock

import kotlinx.coroutines.flow.StateFlow
import pl.dmq.peering.feature.remote.CommandSink
import pl.dmq.peering.feature.remote.RemoteUiState
import pl.dmq.peering.feature.remote.SourceGrouping
import pl.dmq.peering.wire.CaptureCatalog
import pl.dmq.peering.wire.CaptureSource
import pl.dmq.peering.wire.CaptureSourceDescriptor
import pl.dmq.peering.wire.OpenNewWindow
import pl.dmq.peering.wire.PerformWindowAction
import pl.dmq.peering.wire.QuitApplication
import pl.dmq.peering.wire.SetCaptureSource
import pl.dmq.peering.wire.WindowAction

/** The Mac's apps on the phone's dock, and what tapping or long pressing one does. [state] is read each time, so it is always the latest. */
class DockApps(
    private val sink: CommandSink,
    private val launcher: ApplicationLauncher,
    private val usage: ApplicationUsage?,
    private val state: () -> RemoteUiState,
) {
    /** The few apps the dock has room for. Empty for a host that is not a Mac, which has no Dock to copy. */
    fun apps(limit: Int): List<DockApp> {
        val current = state()
        val catalog = current.catalog ?: return emptyList()
        if (!current.sourcesFeatures.windowControls) return emptyList()
        val picked = DockApplicationOrder.picks(rowsOf(catalog), usage?.counts.orEmpty(), limit, Entry::bundleIdentifier)
        return picked.mapNotNull { row -> row.app.bundleIdentifier?.let { DockApp(it, row.app.title, row.app.iconData, row.isRunning) } }
    }

    /** Reading every installed app out of the catalogue is not free, and the dock asks on every recomposition, so the last answer is kept for the catalogue it was made from. */
    private var memo: Pair<CaptureCatalog, List<DockApplicationRow<Entry>>>? = null

    private fun rowsOf(catalog: CaptureCatalog): List<DockApplicationRow<Entry>> {
        memo?.takeIf { it.first === catalog }?.let { return it.second }
        val rows = DockApplicationOrder.rows(
            dock = catalog.dockBundleIdentifiers.orEmpty(),
            running = catalog.applications.map(::entry),
            installed = SourceGrouping.installedApplications(catalog).map { Entry(it.bundleIdentifier, it.title, it.iconData) },
            runningBundles = catalog.runningBundleIdentifiers.orEmpty().toSet(),
            bundleIdentifier = Entry::bundleIdentifier,
        )
        memo = catalog to rows
        return rows
    }

    /** The app whose picture is on screen, or null when it is a display, a mosaic or nothing. */
    fun shownApplication(): String? {
        val current = state()
        return shownApplicationOf(current.catalog, current.chosenSource)
    }

    /** The launches in flight, which a spinner watches. */
    val launches: StateFlow<PendingLaunches> get() = launcher.launches

    fun pruneLaunches() = launcher.prune()

    fun isLaunching(app: DockApp): Boolean = launcher.isLaunching(app.bundleIdentifier, shownApplication())

    fun isInView(app: DockApp): Boolean = shownApplication() == app.bundleIdentifier

    /** A second tap on the app already in view gives the whole screen back: a single app's window is hard to get out of otherwise. */
    fun tap(app: DockApp) {
        val display = state().catalog?.displays?.firstOrNull()
        if (isInView(app) && display != null) sink.send(SetCaptureSource(display.source)) else open(app)
    }

    /** The menu of [app]. Kill App only for a Mac that said it reads the command, and only for an app that runs. */
    fun menu(app: DockApp): List<DockAppAction> {
        val current = state()
        val windowIds = windowsOf(app.bundleIdentifier, current.catalog)
        return buildList {
            add(DockAppAction.NewWindow)
            add(DockAppAction.Open)
            if (windowIds.isNotEmpty()) {
                add(DockAppAction.Minimise(windowIds))
                add(DockAppAction.Close(windowIds))
            }
            if (app.isRunning && current.sourcesFeatures.quitsApplications) add(DockAppAction.KillApp)
        }
    }

    fun perform(app: DockApp, action: DockAppAction) {
        when (action) {
            DockAppAction.NewWindow -> sink.send(OpenNewWindow(app.bundleIdentifier))
            DockAppAction.Open -> open(app)
            is DockAppAction.Minimise -> action.windowIds.forEach { sink.send(PerformWindowAction(it, WindowAction.MINIMIZE)) }
            is DockAppAction.Close -> action.windowIds.forEach { sink.send(PerformWindowAction(it, WindowAction.CLOSE)) }
            DockAppAction.KillApp -> sink.send(QuitApplication(app.bundleIdentifier))
        }
    }

    private fun open(app: DockApp) {
        launcher.open(app.bundleIdentifier, shownApplication())
    }

    private fun windowsOf(bundleIdentifier: String, catalog: CaptureCatalog?): List<Long> =
        catalog?.windows.orEmpty().filter { it.bundleIdentifier == bundleIdentifier }.mapNotNull { (it.source as? CaptureSource.Window)?.id }

    /** An app as either the running list or the installed list describes it. */
    private class Entry(val bundleIdentifier: String?, val title: String, val iconData: String?)

    private fun entry(descriptor: CaptureSourceDescriptor) = Entry(descriptor.bundleIdentifier, descriptor.title, descriptor.iconPNGData)
}

/** The bundle identifier of the app [chosen] shows, or null when it is a display, a mosaic or nothing the catalogue describes. */
fun shownApplicationOf(catalog: CaptureCatalog?, chosen: CaptureSource?): String? {
    if (catalog == null || chosen == null) return null
    return (catalog.displays + catalog.applications + catalog.windows).firstOrNull { it.source == chosen }?.bundleIdentifier
}
