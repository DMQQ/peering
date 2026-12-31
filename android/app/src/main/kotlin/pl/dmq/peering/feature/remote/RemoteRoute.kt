package pl.dmq.peering.feature.remote

import android.content.res.Configuration
import android.os.SystemClock
import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.imePadding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.feature.files.FileShare
import pl.dmq.peering.feature.files.ShareRequest
import pl.dmq.peering.ui.wiring.findActivity
import pl.dmq.peering.feature.remote.caret.CaretConditions
import pl.dmq.peering.feature.remote.caret.CaretFollowEffects
import pl.dmq.peering.feature.remote.caret.LocalTypingArea
import pl.dmq.peering.feature.remote.caret.TypingArea
import pl.dmq.peering.feature.remote.caret.reportsTypingCanvas
import pl.dmq.peering.feature.remote.dictation.rememberVoiceDictation
import pl.dmq.peering.feature.remote.notice.SessionNotices
import pl.dmq.peering.feature.remote.dock.ApplicationLauncher
import pl.dmq.peering.feature.remote.dock.CentredWindowPicker
import pl.dmq.peering.feature.remote.dock.DockApps
import pl.dmq.peering.feature.remote.dock.LocalDockApps
import pl.dmq.peering.feature.remote.search.SearchOverlay
import pl.dmq.peering.feature.settings.DevicePrefs
import pl.dmq.peering.testing.RemoteBridge
import pl.dmq.peering.feature.sessionmode.commands
import pl.dmq.peering.ui.kit.LocalBorderless
import pl.dmq.peering.ui.kit.LocalTourAnchors
import pl.dmq.peering.ui.kit.TourAnchors
import pl.dmq.peering.wire.ReportDeviceOrientation
import pl.dmq.peering.feature.remote.caret.LocalCaretResume
import pl.dmq.peering.session.screen.pointer.PointerDriver
import pl.dmq.peering.session.screen.pointer.StickPolicy
import pl.dmq.peering.session.screen.panel.TrackpadDue
import pl.dmq.peering.wire.spaces

/** The remote screen for a connected computer: the picture, the chrome over it, the panels, and the keyboard. */
@Composable
fun RemoteRoute(model: RemoteModel) {
    val state by model.state.collectAsState()
    val prefs by model.prefs.prefs.collectAsState()
    val customMacros by model.macros.custom.collectAsState()
    val screen = rememberSaveable(saver = SessionScreenState.Saver) { SessionScreenState() }
    val scope = rememberCoroutineScope()
    val presenters = rememberSessionPresenters(model, state, prefs, screen, scope)
    val canvas = presenters.canvas
    val keyboard = presenters.keyboard
    val actions = presenters.actions
    canvas.onTileTapped = rememberTileTap(model, state)
    val spaceDisplay = state.catalog?.spaces?.displays?.firstOrNull()
    canvas.onSwiped = { swipe -> swipe.commands(spaceDisplay, state.sourcesFeatures.desktops).forEach(model.commands::send) }
    val canvasState by canvas.state.collectAsState()
    val landscape = LocalConfiguration.current.orientation == Configuration.ORIENTATION_LANDSCAPE
    val trackpadOpen = screen.openPanel == SessionPanel.TRACKPAD
    val stickShown = StickPolicy.shows(state.showsMosaic, landscape, trackpadOpen)
    canvas.sideways = { landscape }
    canvas.stickAllowed = { StickPolicy.shows(state.showsMosaic, landscape, screen.openPanel == SessionPanel.TRACKPAD) }
    TrackpadEffects(screen, landscape, state)
    val latches by keyboard.latches.collectAsState()
    var lastHostName by rememberSaveable { mutableStateOf<String?>(null) }
    state.hostName?.let { lastHostName = it }
    val overlay = sessionOverlay(state, lastHostName)
    ReportOrientation(model, ready = state.hostName != null)
    val pill = rememberStatusPill(model, scope, ready = state.hostName != null)
    val typingArea = remember { TypingArea() }
    canvas.onPictureTap = {
        if (pill.expanded) pill.collapse()
        val closes = screen.openPanel != null && screen.openPanel != SessionPanel.TRACKPAD
        if (closes) screen.closePanel()
        closes
    }
    LaunchedEffect(pill.expanded) {
        if (!pill.expanded) return@LaunchedEffect
        // One thing at a time: with the keyboard up too, there was hardly any picture left between them.
        screen.hideKeyboard()
        model.refreshHostSettings()
    }
    SessionEffects(state, prefs, screen, presenters)
    SessionWindow()
    RemoteBridge(screen, pill, actions, model.clipboard)
    RemoteBackHandler(screen)
    val pictureView = remember { PictureViewHolder() }
    val handlers = chromeHandlers(model, screen, pill, actions, canvas, keyboard, latches, presenters.follower, rememberVoiceDictation(), shareScreenshot(pictureView, scope))
    val chrome = chromeState(state, prefs, screen, overlay, pill, canvasState, filesAvailable = LocalFilesPanel.current != null, rememberSessionReadings(model), model.hostId, model.privacyMode.value)
    val panelContext = PanelContext(model, state, prefs, screen, actions, keyboard, presenters.sources, presenters.driver, canvas, customMacros, overlay)

    val hints = LocalScreenHints.current
    val tour = remember(hints) { SessionTourState(hints) }
    val anchors = remember { TourAnchors() }
    val tourReady = state.pictureState == PictureState.LIVE && state.hostName != null && !state.showsMosaic && !screen.immersive

    CompositionLocalProvider(
        LocalBorderless provides true,
        LocalTourAnchors provides anchors.takeIf { tour.tourDue },
        LocalTourTarget provides tour.target,
        LocalTypingArea provides typingArea,
        LocalCaretResume provides if (canvasState.caretReleased) canvas::resumeCaretFollow else null,
        LocalDockApps provides presenters.dockApps,
    ) {
        Box(modifier = Modifier.fillMaxSize().background(Color.Black)) {
            // The picture keeps the whole screen when the keyboard rises: the viewport lifts it above the bar instead.
            val cutout = Modifier.fillMaxSize().pictureFrame(landscape && !screen.immersive, state.picturePixels)
            val pictureName = stringResource(R.string.remote_picture, lastHostName ?: stringResource(R.string.remote_computer_fallback))
            RemoteCanvas(canvas, model.surface, pictureView, pictureName, cutout.reportsTypingCanvas())
            if (tour.tourDue) PictureTourAnchors(canvasState, cutout)
            MosaicChrome(state, canvasState, canvas, presenters.sources, cutout)
            PointerLayer(canvasState, ChromePolicy.cursorShown(state.pictureState, state.showsMosaic), stickShown, cutout)
            if (!landscape) StatusBarBacking()
            WindowControlsLayer(model, state, canvasState, canvas, typingArea, cutout)
            SessionNotices(state, screen, model::onRetryPicture) { model.onHubEntry(HubEntry.DISCONNECT) }
            Box(modifier = Modifier.fillMaxSize().imePadding()) {
                RemoteChrome(chrome, handlers, panel = { RemotePanel(it, panelContext) })
            }
            PointerControlsLayer(canvas, canvasState, canvas.picture.canvas, stickShown, landscape, cutout)
            ZoomPillLayer(canvasState, canvas, screen, typingArea, pill.expanded, state.showsMosaic, landscape, cutout)
            SurroundingsEffect(canvas, typingArea, screen, landscape, inset = landscape && screen.immersive)
            KeyboardBridge(presenter = keyboard, shown = screen.keyboardShown, onDismissed = screen::hideKeyboard)
            val conditions = CaretConditions(prefs.zoomsToTextFields, screen.keyboardShown, pill.expanded, state.showsMosaic, pointerScreen(state).width)
            CaretFollowEffects(canvas, typingArea, state.hostField?.state?.caret, conditions)
            SessionTour(tour, anchors, tourReady, landscape)
            SearchOverlay(model, state, screen, actions, presenters.sources)
            CentredWindowPicker(presenters.dockApps, ready = state.hostName != null)
            RemoteDialogs(model, screen, actions, customMacros, lastHostName)
        }
    }
}

private class SessionPresenters(
    val driver: PointerDriver,
    val canvas: RemoteCanvasPresenter,
    val keyboard: KeyboardPresenter,
    val sources: SourcesPresenter,
    val actions: RemoteActions,
    val follower: TextFieldFollower,
    val dockApps: DockApps,
)

@Composable
private fun rememberSessionPresenters(
    model: RemoteModel,
    state: RemoteUiState,
    prefs: DevicePrefs,
    screen: SessionScreenState,
    scope: CoroutineScope,
): SessionPresenters {
    val prefsNow = rememberUpdatedState(prefs)
    val stateNow = rememberUpdatedState(state)
    val presenters = remember(model) {
        val input = MosaicGate(model.commands) { stateNow.value.showsMosaic }
        val driver = PointerDriver(input::send, { pointerScreen(stateNow.value) }) { prefsNow.value.pointerSpeed }
        val keyboard = KeyboardPresenter(input) { prefsNow.value.keyboardMode }
        val launcher = ApplicationLauncher(input, model.applicationUsage) { SystemClock.elapsedRealtime() / MILLIS_PER_SECOND }
        SessionPresenters(
            driver = driver,
            canvas = RemoteCanvasPresenter(driver),
            keyboard = keyboard,
            sources = SourcesPresenter(input, launcher),
            actions = RemoteActions(model, input, screen, keyboard),
            follower = TextFieldFollower(),
            dockApps = DockApps(input, launcher, model.applicationUsage) { stateNow.value },
        )
    }
    DisposableEffect(presenters) { onDispose { presenters.driver.releaseAll() } }
    ClickHaptic(presenters.driver)
    return presenters
}

/** Upright the trackpad is up whenever nothing else is, and a turn to landscape puts any panel away. */
@Composable
private fun TrackpadEffects(screen: SessionScreenState, landscape: Boolean, state: RemoteUiState) {
    LaunchedEffect(landscape) { if (landscape) screen.closePanel() }
    val due = TrackpadDue.isDue(
        landscape = landscape,
        dismissed = screen.trackpadDismissed,
        panelOpen = screen.openPanel != null,
        keyboardShown = screen.keyboardShown,
        mosaic = state.showsMosaic,
        immersive = screen.immersive,
        ready = state.hostName != null,
    )
    LaunchedEffect(due) { if (due) screen.showPanel(SessionPanel.TRACKPAD) }
}

private fun sessionOverlay(state: RemoteUiState, hostName: String?): SessionOverlayState =
    SessionOverlayState.of(
        hostName = hostName,
        latencyMs = state.latencyMs,
        path = state.path,
        picture = state.pictureState,
        reconnecting = state.reconnecting,
        relayMinutesLeft = state.relayMinutesLeft,
        movedPath = state.movedPath,
    )

@Composable
private fun SessionEffects(state: RemoteUiState, prefs: DevicePrefs, screen: SessionScreenState, presenters: SessionPresenters) {
    val canvas = presenters.canvas
    val keyboard = presenters.keyboard
    val follower = presenters.follower
    LaunchedEffect(state.hostPointer) { state.hostPointer?.let { presenters.driver.adopt(it.point) } }
    LaunchedEffect(state.mosaic) { canvas.setMosaic(state.mosaic) }
    // A focus that moved while another mode was up is stale, so it does not open the keyboard on arrival.
    val focusOnArrival = remember { state.hostTextFocus?.serial }
    LaunchedEffect(state.hostTextFocus?.serial) {
        val focus = state.hostTextFocus?.takeIf { it.serial != focusOnArrival } ?: return@LaunchedEffect
        keyboard.onHostFocusMoved()
        val move = follower.onFocus(
            editable = focus.isEditable,
            enabled = prefs.opensKeyboardForTextFields,
            mosaic = state.showsMosaic,
            panelOpen = screen.searchShown || (screen.openPanel != null && screen.openPanel != SessionPanel.TRACKPAD),
            keyboardShown = screen.keyboardShown,
        )
        when (move) {
            KeyboardMove.OPEN -> screen.toggleKeyboard()
            KeyboardMove.CLOSE -> screen.hideKeyboard()
            KeyboardMove.NONE -> Unit
        }
    }
    LaunchedEffect(state.hostField?.serial) {
        val field = state.hostField ?: return@LaunchedEffect
        keyboard.onHostField(field.state.text)
        while (true) {
            delay(keyboard.hostFieldWait() ?: break)
            keyboard.releaseHostField()
        }
    }
    LaunchedEffect(state.picturePixels, state.pictureIdentity) {
        if (!canvas.onPictureChanged(state.picturePixels, state.pictureIdentity)) canvas.endCaretFollow()
    }
}

/** Copies the picture and hands it to the system's share sheet, which also offers saving it. Stays on the phone. */
@Composable
private fun shareScreenshot(pictureView: PictureViewHolder, scope: CoroutineScope): () -> Unit {
    val context = LocalContext.current
    return {
        scope.launch {
            val window = context.findActivity()?.window
            val png = window?.let { PictureShot.png(pictureView.view, it) }
            val shared = png != null && FileShare.share(context, ShareRequest("Peering screenshot.png", png, "image/png"), context.getString(R.string.remote_screenshot_share))
            if (!shared) Toast.makeText(context, R.string.remote_screenshot_failed, Toast.LENGTH_SHORT).show()
        }
    }
}

/** Tells the computer which way the phone is held, so it can shape what it sends. A host that did not declare it is not sent it. */
@Composable
private fun ReportOrientation(model: RemoteModel, ready: Boolean) {
    val landscape = LocalConfiguration.current.orientation == Configuration.ORIENTATION_LANDSCAPE
    LaunchedEffect(landscape, ready) {
        if (ready) model.commands.send(ReportDeviceOrientation(landscape))
    }
}

@Composable
private fun rememberStatusPill(model: RemoteModel, scope: CoroutineScope, ready: Boolean): StatusPillPresenter {
    val pill = remember { StatusPillPresenter(scope, memory = model.statusPillMemory) }
    LaunchedEffect(ready) { pill.onReady(ready) }
    return pill
}

@Composable
private fun RemoteBackHandler(screen: SessionScreenState) {
    BackHandler {
        when (screen.backStep()) {
            // Put away with its button's effect, or it would come straight back.
            BackStep.CLOSE_PANEL -> if (screen.openPanel == SessionPanel.TRACKPAD) screen.togglePanel(SessionPanel.TRACKPAD) else screen.closePanel()
            BackStep.HIDE_KEYBOARD -> screen.hideKeyboard()
            BackStep.ASK_TO_LEAVE -> screen.leaveAsked = true
        }
    }
}

private const val MILLIS_PER_SECOND = 1000.0
