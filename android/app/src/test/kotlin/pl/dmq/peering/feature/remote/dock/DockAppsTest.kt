package pl.dmq.peering.feature.remote.dock

import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.screen.dock.ApplicationUsage
import pl.dmq.peering.session.screen.dock.AppActionKind
import pl.dmq.peering.wire.RaiseApplication
import pl.dmq.peering.feature.remote.RecordingCommandSink
import pl.dmq.peering.feature.remote.RemoteUiState
import pl.dmq.peering.feature.remote.SourcesFeatures
import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.wire.CaptureCatalog
import pl.dmq.peering.wire.CaptureSource
import pl.dmq.peering.wire.CaptureSourceDescriptor
import pl.dmq.peering.wire.CaptureSourceKind
import pl.dmq.peering.wire.LaunchApplication
import pl.dmq.peering.wire.OpenNewWindow
import pl.dmq.peering.wire.PerformWindowAction
import pl.dmq.peering.wire.PixelSize
import pl.dmq.peering.wire.QuitApplication
import pl.dmq.peering.wire.SetCaptureSource
import pl.dmq.peering.wire.WindowAction

class DockAppsTest {
    private val sink = RecordingCommandSink()
    private var now = 100.0
    private val store = object : KeyValueStore {
        private val values = mutableMapOf<String, String>()

        override fun read(key: String): String? = values[key]

        override fun write(key: String, value: String) {
            values[key] = value
        }
    }
    private val usage = ApplicationUsage(store, "mac")
    private val launcher = ApplicationLauncher(sink, usage) { now }

    private fun descriptor(source: CaptureSource, kind: CaptureSourceKind, bundle: String? = null) =
        CaptureSourceDescriptor(source.stableId, kind, bundle ?: "Display", bundleIdentifier = bundle, source = source, pixelSize = PixelSize(100.0, 100.0))

    private fun installed(bundle: String) = buildJsonObject {
        put("bundleIdentifier", bundle)
        put("title", bundle)
    }

    private val display = descriptor(CaptureSource.Display(1), CaptureSourceKind.DISPLAY)
    private val safariApp = descriptor(CaptureSource.Application(10), CaptureSourceKind.APPLICATION, "com.apple.Safari")
    private val safariWindows = listOf(
        descriptor(CaptureSource.Window(21), CaptureSourceKind.WINDOW, "com.apple.Safari"),
        descriptor(CaptureSource.Window(22), CaptureSourceKind.WINDOW, "com.apple.Safari"),
    )
    private val catalog = CaptureCatalog(
        displays = listOf(display),
        applications = listOf(safariApp),
        windows = safariWindows,
        installedApplications = listOf(installed("com.apple.Safari"), installed("com.apple.Notes"), installed("com.apple.Mail")),
        dockBundleIdentifiers = listOf("com.apple.Notes", "com.apple.Safari"),
        runningBundleIdentifiers = listOf("com.apple.Safari", "com.apple.Mail"),
    )
    private var state = RemoteUiState.INITIAL.copy(catalog = catalog, sourcesFeatures = SourcesFeatures(windowControls = true))

    private fun dock() = DockApps(sink, launcher, usage) { state }

    @Test
    fun theDockLeadsWithWhatIsOpenThenTheDocksOrder() {
        val apps = dock().apps(perPage = 3)

        assertEquals(listOf("com.apple.Safari", "com.apple.Mail", "com.apple.Notes"), apps.map { it.bundleIdentifier })
        assertEquals(listOf(true, true, false), apps.map { it.isRunning })
    }

    @Test
    fun aHostThatIsNotAMacHasNoDockToCopy() {
        state = state.copy(sourcesFeatures = SourcesFeatures())

        assertTrue(dock().apps(perPage = 3).isEmpty())
    }

    @Test
    fun aTapOpensTheAppOnceAndCountsIt() {
        val dock = dock()
        val notes = dock.apps(3).single { it.bundleIdentifier == "com.apple.Notes" }

        dock.tap(notes)
        dock.tap(notes)

        assertEquals(listOf(LaunchApplication("com.apple.Notes")), sink.sent)
        assertEquals(mapOf("com.apple.Notes" to 1), usage.counts)
        assertTrue(dock.isLaunching(notes))
    }

    @Test
    fun theSpinnerEndsWhenTheAppIsInViewOrTheWaitRunsOut() {
        val dock = dock()
        val notes = dock.apps(3).single { it.bundleIdentifier == "com.apple.Notes" }
        dock.tap(notes)

        now += PendingLaunches.TIMEOUT_SECONDS + 1

        assertFalse(dock.isLaunching(notes))
        dock.tap(notes)
        assertEquals(2, sink.sent.size)
    }

    @Test
    fun tappingTheAppAlreadyInViewShowsTheWholeScreenAgain() {
        state = state.copy(chosenSource = safariApp.source)
        val dock = dock()
        val safari = dock.apps(3).first { it.bundleIdentifier == "com.apple.Safari" }

        assertTrue(dock.isInView(safari))
        dock.tap(safari)

        assertEquals(listOf(SetCaptureSource(display.source)), sink.sent)
    }

    @Test
    fun closingAllWindowsClosesEachAndNewWindowAsksForOne() {
        val dock = dock()
        val safari = dock.first("com.apple.Safari")

        dock.perform(safari, AppActionKind.CLOSE_WINDOWS)
        dock.perform(safari, AppActionKind.NEW_WINDOW)

        assertEquals(
            listOf(
                PerformWindowAction(21, WindowAction.CLOSE),
                PerformWindowAction(22, WindowAction.CLOSE),
                OpenNewWindow("com.apple.Safari"),
            ),
            sink.sent,
        )
    }

    @Test
    fun anAppWithNoWindowOffersNothingToClose() {
        val dock = dock()

        assertEquals(listOf(AppActionKind.OPEN, AppActionKind.NEW_WINDOW), dock.actions(dock.first("com.apple.Mail")))
    }

    @Test
    fun quitAndBringUpAreOfferedOnlyForARunningAppOnAMacThatReadsThem() {
        val older = dock()
        assertFalse(AppActionKind.QUIT in older.actions(older.first("com.apple.Safari")))

        state = state.copy(sourcesFeatures = SourcesFeatures(windowControls = true, quitsApplications = true, raisesApplications = true))
        val newer = dock()
        val safari = newer.first("com.apple.Safari")
        assertTrue(AppActionKind.QUIT in newer.actions(safari))
        assertFalse(AppActionKind.QUIT in newer.actions(newer.first("com.apple.Notes")))

        newer.perform(safari, AppActionKind.BRING_UP)
        newer.perform(safari, AppActionKind.QUIT)

        assertEquals(listOf(SetCaptureSource(display.source), RaiseApplication("com.apple.Safari"), QuitApplication("com.apple.Safari")), sink.sent)
    }

    private fun DockApps.apps(perPage: Int): List<DockApp> = pages(perPage + 2, emptyList()).firstOrNull().orEmpty()

    private fun DockApps.first(bundleIdentifier: String): DockApp = apps(8).first { it.bundleIdentifier == bundleIdentifier }

    @Test
    fun anAppWithTwoWindowsIsAskedAboutAndOneWithOneIsNot() {
        val apps = dock()

        assertTrue(apps.askWhichWindow("com.apple.Safari"))
        assertEquals("com.apple.Safari", apps.windowQuestion()?.bundleIdentifier)

        apps.dropWindowQuestion()
        assertNull(apps.windowQuestion())

        state = state.copy(catalog = catalog.copy(windows = safariWindows.take(1)))
        assertFalse(apps.askWhichWindow("com.apple.Safari"))
        assertNull(apps.windowQuestion())
    }

    @Test
    fun theQuestionGoesAwayWithTheAppsLastWindow() {
        val apps = dock()
        apps.askWhichWindow("com.apple.Safari")

        state = state.copy(catalog = catalog.copy(applications = emptyList(), windows = emptyList()))

        assertNull(apps.windowQuestion())
    }

    @Test
    fun theCardOfTheAppInViewLeadsBackToTheDesktop() {
        val safari = DockApp("com.apple.Safari", "Safari", null, isRunning = true)
        val apps = dock()
        state = state.copy(chosenSource = display.source)
        assertFalse(AppActionKind.BACK_TO_DESKTOP in apps.cardActions(safari))

        state = state.copy(chosenSource = safariWindows[0].source)
        assertEquals(AppActionKind.BACK_TO_DESKTOP, apps.cardActions(safari).first())
        apps.perform(safari, AppActionKind.BACK_TO_DESKTOP)
        assertEquals(listOf(SetCaptureSource(display.source)), sink.sent)
    }
}
