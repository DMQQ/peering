package pl.dmq.peering.feature.remote

import android.os.SystemClock
import androidx.compose.runtime.Composable
import kotlin.math.roundToInt
import pl.dmq.peering.feature.remote.dictation.VoiceDictation
import pl.dmq.peering.feature.settings.DevicePrefs
import pl.dmq.peering.session.screen.HostSettingsForm
import pl.dmq.peering.wire.CaptureSource
import pl.dmq.peering.wire.HostSettings
import pl.dmq.peering.wire.SetCaptureSource

internal fun chromeState(
    state: RemoteUiState,
    prefs: DevicePrefs,
    screen: SessionScreenState,
    overlay: SessionOverlayState,
    pill: StatusPillPresenter,
    canvas: CanvasUiState,
    filesAvailable: Boolean,
    readings: SessionReadings,
    hostId: String?,
    darkened: Boolean,
): ChromeState = ChromeState(
    shown = ChromePolicy.shown(screen.immersive, state.pictureState, state.reconnecting),
    immersive = screen.immersive,
    overlay = overlay,
    status = StatusUi(
        overlay = overlay,
        sourceTitle = state.sourceTitle,
        mosaicWindows = state.mosaic?.tiles?.size,
        darkened = darkened,
        screenControls = state.screenControls,
        zoomPercent = (canvas.zoom * 100).roundToInt().takeIf { it > ZOOMED_PERCENT },
        terminalOffered = HubPresenter().offeredTabs(state.capabilities).isNotEmpty(),
        runningTerminals = state.runningTerminals,
        terminalAttention = state.terminalAttention,
        canReturnToMosaic = state.canReturnToMosaic,
        soundOn = prefs.playsComputerSound,
        showsPing = prefs.showsPing,
        showsVideoStats = prefs.showsVideoStats,
        host = HostSettingsForm(HostSettings(), state.hostSettings, state.changesHostSettings),
        rate = readings.rate,
        wallpaper = readings.wallpaper,
    ),
    statusExpanded = pill.expanded,
    openPanel = screen.openPanel,
    keyboardShown = screen.keyboardShown,
    profile = ApplicationProfiles.forBundle(state.sourceBundleId),
    stickShown = canvas.stick != null,
    mosaic = state.showsMosaic,
    macHost = !state.windowsHost,
    oneWindow = !state.showsMosaic && isOneWindow(state),
    hostId = hostId,
    bundleId = state.sourceBundleId ?: state.frontmostApp?.bundleIdentifier,
    suggestion = suggestionContext(state, screen.keyboardShown),
    filesAvailable = filesAvailable,
)

@Composable
internal fun chromeHandlers(
    model: RemoteModel,
    screen: SessionScreenState,
    pill: StatusPillPresenter,
    actions: RemoteActions,
    canvas: RemoteCanvasPresenter,
    keyboard: KeyboardPresenter,
    latches: Map<StickyModifier, ModifierLatch>,
    follower: TextFieldFollower,
    dictation: VoiceDictation,
    onScreenshot: () -> Unit,
): ChromeHandlers = ChromeHandlers(
    status = StatusActions(
        onLock = actions::lock,
        onToggleDark = actions::toggleDark,
        onSleep = { screen.sleepAsked = true },
        onScreenshot = onScreenshot,
        onResetZoom = canvas::fitToCanvas,
        onImmersive = {
            pill.collapse()
            screen.enterImmersive()
        },
        onStepAway = model::onStepAway,
        onOpenTerminal = { model.onHubEntry(HubEntry.HUB) },
        onChangeMode = model::onChangeMode,
        onDisconnect = { model.onHubEntry(HubEntry.DISCONNECT) },
        onBackToMosaic = { model.state.value.rememberedMosaic?.let { model.commands.send(SetCaptureSource(CaptureSource.Mosaic(it))) } },
        onCloseMosaic = model::closeMosaic,
        onToggleSound = { model.prefs.update { it.copy(playsComputerSound = !it.playsComputerSound) } },
        onScreenScale = { model.changeHostSettings(HostSettings(screenScale = it)) },
        onHoldingScreenScale = { holding -> if (holding) pill.hold() else pill.release() },
        onSearch = screen::openSearch,
    ),
    onPillTap = pill::onTap,
    onReveal = screen::leaveImmersive,
    onPanel = screen::togglePanel,
    onClosePanel = screen::closePanel,
    onKeyboard = {
        follower.keyboardToggledByHand()
        screen.toggleKeyboard()
    },
    onKey = actions::sendKey,
    onDelete = keyboard::onSoftKeyboardDelete,
    onChord = { action -> if (action.confirms) screen.quitAsked = true else actions.sendKey(action.keyCode, action.modifiers) },
    onNotch = canvas::wheel,
    keyboardKeys = KeyboardKeys(
        latches = latches,
        onHide = {
            follower.keyboardToggledByHand()
            screen.hideKeyboard()
        },
        onModifier = { keyboard.onModifierTap(it, SystemClock.uptimeMillis()) },
        onKey = actions::sendKey,
        onEnter = keyboard::pressEnter,
        dictation = dictation,
        onDictated = keyboard::onDictated,
        mode = screen.keyStripMode,
        suggestions = suggestionContext(model.state.value, screen.keyboardShown).takeIf { model.prefs.prefs.value.suggestsActions },
        windowsHost = model.state.value.windowsHost,
    ),
)

private fun isOneWindow(state: RemoteUiState): Boolean {
    val chosen = state.chosenSource ?: return false
    return state.catalog?.displays.orEmpty().none { it.source == chosen }
}

private const val ZOOMED_PERCENT = 101
