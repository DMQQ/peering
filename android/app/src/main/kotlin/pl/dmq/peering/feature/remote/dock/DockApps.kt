package pl.dmq.peering.feature.remote.dock

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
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
import pl.dmq.peering.wire.RaiseApplication
import pl.dmq.peering.wire.RefreshSourceThumbnails
import pl.dmq.peering.session.screen.dock.AppActionKind
import pl.dmq.peering.session.screen.dock.ApplicationUsage
import pl.dmq.peering.session.screen.dock.DockApplicationOrder
import pl.dmq.peering.session.screen.dock.DockApplicationRow
import pl.dmq.peering.session.screen.dock.DockLayout
import pl.dmq.peering.session.screen.dock.DockPaging
import pl.dmq.peering.session.screen.dock.DockStrip

/** The Mac's apps on the phone's dock, and what tapping or long pressing one does. [state] is read each time, so it is always the latest. */
class DockApps(
    private val sink: CommandSink,
    private val launcher: ApplicationLauncher,
    private val usage: ApplicationUsage?,
    private val state: () -> RemoteUiState,
) {
    /**
     * The dock's pages of apps: the person's pinned ones in their order over as many pages as they need, else one page of the
     * picks. Empty for a host that is not a Mac, which has no Dock to copy.
     */
    fun pages(columns: Int, pins: List<DockLayout.PinnedApp>): List<List<DockApp>> {
        val current = state()
        val catalog = current.catalog ?: return emptyList()
        if (!current.sourcesFeatures.windowControls) return emptyList()
        val rows = rowsOf(catalog)
        val perPage = DockStrip.appsPerPage(columns)
        if (pins.isNotEmpty()) {
            val chosen = pins.mapNotNull { pin -> rows.firstOrNull { it.app.bundleIdentifier == pin.bundleIdentifier } }
            return DockPaging.pages(chosen.mapNotNull(::dockApp), perPage)
        }
        val picked = DockApplicationOrder.picks(rows, usage?.counts.orEmpty(), perPage, Entry::bundleIdentifier).mapNotNull(::dockApp)
        return if (picked.isEmpty()) emptyList() else listOf(picked)
    }

    private fun dockApp(row: DockApplicationRow<Entry>): DockApp? =
        row.app.bundleIdentifier?.let { DockApp(it, row.app.title, row.app.iconData, row.isRunning) }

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
        val display = mainDisplay()
        if (isInView(app) && display != null) sink.send(SetCaptureSource(display.source)) else open(app)
    }

    /** The apps with something open, for the tray beside a landscape picture. */
    fun running(): List<DockApp> = state().catalog?.applications.orEmpty()
        .mapNotNull { source -> source.bundleIdentifier?.let { DockApp(it, source.title, source.iconPNGData, isRunning = true) } }

    fun windows(app: DockApp): List<CaptureSourceDescriptor> = state().catalog?.windowsOf(app.bundleIdentifier).orEmpty()

    fun offersWindowChoice(app: DockApp): Boolean = state().catalog?.offersWindowChoice(app.bundleIdentifier) == true

    /** The app picked away from the dock whose windows the middle of the screen asks about. */
    private var asked by mutableStateOf<String?>(null)

    /** Puts the question up and says so, when the app has more than one window. */
    fun askWhichWindow(bundleIdentifier: String): Boolean {
        if (state().catalog?.offersWindowChoice(bundleIdentifier) != true) return false
        asked = bundleIdentifier
        return true
    }

    fun dropWindowQuestion() {
        asked = null
    }

    /** The app asked about, or null when nothing is or its last window has closed. */
    fun windowQuestion(): DockApp? {
        val bundle = asked ?: return null
        val catalog = state().catalog ?: return null
        val window = catalog.windowsOf(bundle).firstOrNull() ?: return null
        val running = catalog.applications.firstOrNull { it.bundleIdentifier == bundle }
        return DockApp(bundle, running?.title ?: window.subtitle ?: window.title, running?.iconPNGData ?: window.iconPNGData, isRunning = true)
    }

    /** What the card offers: [actions], and the way back for the app in view, whose own icon now asks for a window. */
    fun cardActions(app: DockApp): List<AppActionKind> =
        listOfNotNull(AppActionKind.BACK_TO_DESKTOP.takeIf { isInView(app) && mainDisplay() != null }) + actions(app)

    private fun mainDisplay(): CaptureSourceDescriptor? = state().catalog?.displays?.firstOrNull()

    fun actions(app: DockApp): List<AppActionKind> {
        val features = state().sourcesFeatures
        return AppActionKind.offered(app.isRunning, windows(app).isNotEmpty(), features.raisesApplications, features.quitsApplications)
    }

    fun perform(app: DockApp, action: AppActionKind) {
        when (action) {
            AppActionKind.BACK_TO_DESKTOP -> mainDisplay()?.let(::show)
            AppActionKind.BRING_UP -> bringUp(app)
            AppActionKind.OPEN -> open(app)
            AppActionKind.NEW_WINDOW -> sink.send(OpenNewWindow(app.bundleIdentifier))
            AppActionKind.CLOSE_WINDOWS -> windows(app).mapNotNull { (it.source as? CaptureSource.Window)?.id }
                .forEach { sink.send(PerformWindowAction(it, WindowAction.CLOSE)) }
            AppActionKind.QUIT -> sink.send(QuitApplication(app.bundleIdentifier))
        }
    }

    fun show(window: CaptureSourceDescriptor) = sink.send(SetCaptureSource(window.source))

    fun refreshThumbnails() = sink.send(RefreshSourceThumbnails)

    /** Raised on the computer and seen on its screen: a phone showing one window or app goes back to the whole display first. */
    private fun bringUp(app: DockApp) {
        val catalog = state().catalog
        val main = catalog?.displays?.firstOrNull()
        if (main != null && catalog.displays.none { it.source == state().chosenSource }) sink.send(SetCaptureSource(main.source))
        sink.send(RaiseApplication(app.bundleIdentifier))
    }

    private fun open(app: DockApp) {
        launcher.open(app.bundleIdentifier, shownApplication())
    }

    /** An app as either the running list or the installed list describes it. */
    private class Entry(val bundleIdentifier: String?, val title: String, val iconData: String?)

    private fun entry(descriptor: CaptureSourceDescriptor) = Entry(descriptor.bundleIdentifier, descriptor.title, descriptor.iconPNGData)
}

/** The bundle identifier of the app [chosen] shows, or null when it is a display, a mosaic or nothing the catalogue describes. */
fun shownApplicationOf(catalog: CaptureCatalog?, chosen: CaptureSource?): String? {
    if (catalog == null || chosen == null) return null
    return (catalog.displays + catalog.applications + catalog.windows).firstOrNull { it.source == chosen }?.bundleIdentifier
}
