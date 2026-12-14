package pl.dmq.peering.ui.nav

import androidx.compose.animation.AnimatedContent
import pl.dmq.peering.ui.kit.modalMotion
import pl.dmq.peering.ui.kit.motionTransition
import pl.dmq.peering.ui.kit.rememberMotionDistances
import android.content.Intent
import androidx.compose.ui.platform.LocalContext
import pl.dmq.peering.feature.sessionmode.ModePicker
import pl.dmq.peering.feature.sessionmode.RemoteDock
import pl.dmq.peering.feature.sessionmode.SessionMode
import pl.dmq.peering.feature.sessionmode.SessionModeMemory
import pl.dmq.peering.feature.sessionmode.ApplicationFavourites
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import pl.dmq.peering.R
import pl.dmq.peering.feature.agents.AgentsRoute
import pl.dmq.peering.feature.agents.ComposerDraftStore
import pl.dmq.peering.feature.agents.FolderRecents
import pl.dmq.peering.feature.agents.FolderRecentsStore
import pl.dmq.peering.feature.files.FilesRoute
import pl.dmq.peering.feature.paywall.PaywallReason
import pl.dmq.peering.billing.PlayBilling
import pl.dmq.peering.feature.paywall.PaywallRoute
import pl.dmq.peering.feature.paywall.RelayAllowanceTracker
import pl.dmq.peering.feature.remote.MacroStore
import pl.dmq.peering.feature.remote.PictureState
import pl.dmq.peering.feature.remote.RemoteModel
import pl.dmq.peering.feature.stage.ConnectingCoverHost
import pl.dmq.peering.feature.stage.LocalMacWallpapers
import pl.dmq.peering.feature.stage.ReconnectTracker
import pl.dmq.peering.feature.stage.ReconnectingOverlay
import pl.dmq.peering.feature.remote.RemoteRoute
import pl.dmq.peering.feature.settings.DevicePreferences
import pl.dmq.peering.feature.settings.SettingsStore
import pl.dmq.peering.session.controller.SessionFailure
import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.session.ports.Clock
import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.wiring.ActiveSession
import pl.dmq.peering.ui.wiring.ChatAgentsPort
import pl.dmq.peering.ui.wiring.ControllerQualityPort
import pl.dmq.peering.ui.wiring.SessionAttachments
import pl.dmq.peering.ui.wiring.ControllerRemoteModel
import pl.dmq.peering.ui.wiring.rememberFileBrowsing
import pl.dmq.peering.ui.wiring.StorePaywallBilling
import pl.dmq.peering.ui.wiring.TerminalHost
import pl.dmq.peering.ui.wiring.SurfacePicture
import pl.dmq.peering.ui.wiring.findActivity
import pl.dmq.peering.testing.SessionBridge
import pl.dmq.peering.feature.remote.HubEntry
import pl.dmq.peering.feature.remote.LocalFilesPanel
import pl.dmq.peering.ui.theme.FailureNotice
import pl.dmq.peering.ui.wiring.messageRes

/** The screens a session presents over its remote screen. The hub is not one: it is its own activity. */
enum class SessionRoute { REMOTE, PAYWALL, PICKER, DOCK }

/**
 * The session's screens, one at a time. Back returns to the remote screen from the others. [onClose] leaves the screen
 * with the session still running; [onDisconnect] runs when the user ends the session.
 */
@Composable
internal fun SessionScreens(
    active: ActiveSession,
    picture: SurfacePicture,
    settings: SettingsStore,
    devicePrefs: DevicePreferences,
    macros: MacroStore,
    billing: PlayBilling,
    relayAllowance: RelayAllowanceTracker,
    modeMemory: SessionModeMemory,
    favouritesStore: KeyValueStore,
    hostName: String?,
    onClose: () -> Unit,
    onDisconnect: () -> Unit,
) {
    var route by rememberSaveable { mutableStateOf(SessionRoute.REMOTE) }
    var spentPaywall by rememberSaveable { mutableStateOf(false) }
    val session by active.controller.state.collectAsState()
    val context = LocalContext.current
    val hubIntent = remember(context) { Intent(context, HubActivity::class.java) }
    val openHub = remember(hubIntent) { { context.startActivity(hubIntent) } }
    val navigation = remember { SessionNavigation(route = { route }, show = { route = it }, openHub = openHub) }
    val modes = rememberSessionModes(active, modeMemory, devicePrefs, ready = session.phase.isReady(), navigation)
    val remote = rememberRemoteModel(active, picture, settings, devicePrefs, macros, relayAllowance, onDisconnect, onClose, openHub, onChangeMode = modes::ask) {
        route = SessionRoute.PAYWALL
    }
    val favourites = remember(active, favouritesStore) { active.target.hostId?.let { ApplicationFavourites(favouritesStore, it) } }
    val browser = active.controller.files
    LaunchedEffect(browser) { browser?.let { active.downloads.watch(it) } }
    QuotaWatch(session.phase, relayAllowance) {
        spentPaywall = true
        route = SessionRoute.PAYWALL
    }
    BackHandler(enabled = route != SessionRoute.REMOTE, onBack = modes::back)
    SessionBridge(active, route, openHub = { remote.onHubEntry(HubEntry.HUB) }, setRoute = { route = it })
    val distances = rememberMotionDistances()
    AnimatedContent(
        targetState = route,
        transitionSpec = {
            motionTransition(modalMotion(initialState != SessionRoute.REMOTE, targetState != SessionRoute.REMOTE), distances)
        },
        label = "sessionRoute",
    ) { shown ->
        when (shown) {
            SessionRoute.REMOTE -> RemoteWithNotice(remote, active, session.phase, hostName, onDisconnect)
            SessionRoute.PAYWALL -> SessionPaywall(billing, relayAllowance, spentPaywall, modes::back)
            SessionRoute.PICKER -> ModePicker(modes.available, modes.mode, (session.phase as? SessionPhase.Ready)?.hostName, modes::choose)
            SessionRoute.DOCK -> RemoteDock(remote, favourites, onShowScreen = { modes.choose(SessionMode.SCREEN) }, onChangeMode = modes::ask)
        }
    }
}

@Composable
private fun rememberRemoteModel(
    active: ActiveSession,
    picture: SurfacePicture,
    settings: SettingsStore,
    devicePrefs: DevicePreferences,
    macros: MacroStore,
    relayAllowance: RelayAllowanceTracker,
    onDisconnect: () -> Unit,
    onClose: () -> Unit,
    openHub: () -> Unit,
    onChangeMode: () -> Unit,
    onOpenPaywall: () -> Unit,
): ControllerRemoteModel {
    val scope = rememberCoroutineScope()
    return remember(active) {
        ControllerRemoteModel(
            controller = active.controller,
            picture = picture,
            scope = scope,
            quality = ControllerQualityPort(active.controller, settings, scope),
            prefs = devicePrefs,
            macros = macros,
            relayAllowance = relayAllowance.allowance,
            onDisconnect = onDisconnect,
            onLeave = onClose,
            onOpenHub = openHub,
            openModeChoice = onChangeMode,
            onOpenPaywall = onOpenPaywall,
        )
    }
}

@Composable
private fun QuotaWatch(phase: SessionPhase, relayAllowance: RelayAllowanceTracker, onQuotaSpent: () -> Unit) {
    LaunchedEffect(phase) {
        if (phase is SessionPhase.Failed && phase.reason == SessionFailure.Quota) {
            relayAllowance.relayRefusedQuota()
            onQuotaSpent()
        }
    }
}

@Composable
private fun SessionPaywall(billing: PlayBilling, relayAllowance: RelayAllowanceTracker, spent: Boolean, onDismiss: () -> Unit) {
    val context = LocalContext.current
    PaywallRoute(
        billing = StorePaywallBilling(billing) { context.findActivity() },
        allowance = relayAllowance.allowance,
        reason = if (spent) PaywallReason.RelayTimeSpent else PaywallReason.Upgrade,
        startsWithAllowanceNotice = false,
        onDismiss = onDismiss,
    )
}

@Composable
private fun RemoteWithNotice(
    remote: RemoteModel,
    active: ActiveSession,
    phase: SessionPhase,
    hostName: String?,
    onDisconnect: () -> Unit,
) {
    val picture by remote.state.collectAsState()
    val shownName = hostName ?: (phase as? SessionPhase.Ready)?.hostName
    val tracker = remember(active) { ReconnectTracker() }
    val filesPanel = remember(active) { filesPanelFor(active) }
    val lastName = remember(active) { mutableStateOf<String?>(null) }
    shownName?.let { lastName.value = it }
    val wallpaper = active.target.hostId?.let(LocalMacWallpapers.current::cached)
    val link = tracker.observe(
        phase = when (phase) {
            is SessionPhase.Ready -> ReconnectTracker.Phase.READY
            is SessionPhase.Reconnecting -> ReconnectTracker.Phase.RECONNECTING
            else -> ReconnectTracker.Phase.OTHER
        },
        path = (phase as? SessionPhase.Ready)?.path,
        redialAttempt = (phase as? SessionPhase.Reconnecting)?.attempt ?: 0,
        picture = picture.pictureState,
    )
    Box(Modifier.fillMaxSize()) {
        CompositionLocalProvider(LocalFilesPanel provides filesPanel) { RemoteRoute(remote) }
        ReconnectingOverlay(
            stage = link.stage.takeIf { active.coverFinished },
            linkRecovered = phase is SessionPhase.Ready,
            reached = link.reached,
            hostName = lastName.value,
            wallpaper = wallpaper,
            onDisconnect = onDisconnect,
        )
        ConnectingCoverHost(
            active = active,
            phase = phase,
            pictureArrived = picture.pictureState != PictureState.WAITING,
            hostName = shownName,
            onDismiss = onDisconnect,
            onGiveUp = onDisconnect,
        )
        if (active.coverFinished || phase is SessionPhase.Ended) SessionEndedNotice(phase)
    }
}

@Composable
private fun SessionEndedNotice(phase: SessionPhase) {
    val notice = when (phase) {
        is SessionPhase.Failed -> stringResource(phase.reason.messageRes())
        SessionPhase.Ended -> stringResource(R.string.session_ended)
        else -> null
    }
    val details = (phase as? SessionPhase.Failed)?.reason?.cause
    if (notice != null) {
        Column(
            modifier = Modifier.fillMaxSize().padding(24.dp),
            verticalArrangement = Arrangement.Bottom,
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            FailureNotice(message = notice, details = details)
        }
    }
}

@Composable
internal fun AgentsScreen(
    active: ActiveSession,
    drafts: ComposerDraftStore,
    folderRecents: FolderRecentsStore,
    guideStore: KeyValueStore,
    clock: Clock,
) {
    val chat = active.controller.agentChat
    if (chat == null) {
        Unavailable(R.string.session_unavailable_agents)
        return
    }
    val resolver = LocalContext.current.contentResolver
    val attachments = remember(active.controller.files, resolver) {
        active.controller.files?.let { SessionAttachments(it, resolver, clock) }
    }
    AgentsRoute(
        port = remember(chat, active.controller.preview, active.controller.routinesOffered) { ChatAgentsPort(chat, active.controller.preview, active.controller.routinesOffered) },
        recents = remember(folderRecents, active.target.hostId) {
            FolderRecents(folderRecents, active.target.hostId.orEmpty())
        },
        declaredAgentIDs = active.controller.declaredAgentIDs,
        draftStore = drafts,
        guideStore = guideStore,
        clock = clock,
        attachments = attachments,
    )
}

private fun filesPanelFor(active: ActiveSession): (@Composable (onClose: () -> Unit) -> Unit)? =
    if (active.controller.files == null) null else { onClose -> FilesScreen(active, onClose, picksToSave = true) }

@Composable
internal fun FilesScreen(active: ActiveSession, onBack: () -> Unit, hosted: Boolean = false, picksToSave: Boolean = false) {
    val browser = active.controller.files
    if (browser == null) {
        Unavailable(R.string.session_unavailable_files)
        return
    }
    val port = rememberFileBrowsing(active, browser)
    FilesRoute(port = port, onBack = onBack, hosted = hosted, picksToSave = picksToSave)
}

@Composable
private fun Unavailable(textRes: Int) {
    Box(modifier = Modifier.fillMaxSize().padding(24.dp), contentAlignment = Alignment.Center) {
        Text(text = stringResource(textRes), style = MaterialTheme.typography.bodyMedium, color = PeeringColors.muted)
    }
}
