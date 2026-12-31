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
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import pl.dmq.peering.R
import pl.dmq.peering.feature.agents.AgentsRoute
import pl.dmq.peering.feature.agents.ChatTabOrder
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
import pl.dmq.peering.session.screen.dock.ApplicationUsage
import pl.dmq.peering.feature.stage.ConnectingCoverHost
import pl.dmq.peering.feature.stage.LocalMacWallpapers
import pl.dmq.peering.feature.stage.ReconnectingOverlay
import pl.dmq.peering.feature.remote.RemoteRoute
import pl.dmq.peering.feature.settings.DevicePreferences
import pl.dmq.peering.feature.settings.SettingsStore
import pl.dmq.peering.session.controller.SessionFailure
import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.session.ports.Clock
import pl.dmq.peering.session.relay.PlanStanding
import kotlinx.coroutines.flow.StateFlow
import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.wiring.ActiveSession
import pl.dmq.peering.ui.wiring.ChatAgentsPort
import pl.dmq.peering.ui.wiring.ControllerQualityPort
import pl.dmq.peering.ui.wiring.SessionAttachments
import pl.dmq.peering.ui.wiring.ControllerRemoteModel
import pl.dmq.peering.ui.wiring.HubRequest
import pl.dmq.peering.ui.wiring.rememberFileBrowsing
import pl.dmq.peering.ui.wiring.rememberPlainBrowsing
import pl.dmq.peering.ui.wiring.StorePaywallBilling
import pl.dmq.peering.ui.wiring.TerminalHost
import pl.dmq.peering.ui.wiring.SurfacePicture
import pl.dmq.peering.ui.wiring.findActivity
import pl.dmq.peering.testing.SessionBridge
import pl.dmq.peering.feature.remote.HubEntry
import pl.dmq.peering.feature.remote.LocalFilesPanel
import pl.dmq.peering.ui.kit.computer.ShowingComputer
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
    plan: StateFlow<PlanStanding>,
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
    val remote = rememberRemoteModel(active, picture, settings, devicePrefs, macros, favouritesStore, relayAllowance, onDisconnect, onClose, openHub, onChangeMode = modes::ask) {
        route = SessionRoute.PAYWALL
    }
    val favourites = remember(active, favouritesStore) { active.target.hostId?.let { ApplicationFavourites(favouritesStore, it) } }
    val browser = active.controller.files
    LaunchedEffect(browser) { browser?.let { active.downloads.watch(it) } }
    QuotaWatch(session.phase, relayAllowance) {
        // The relay also refuses a purchase it does not believe, and the answer to that is not a paywall.
        if (!plan.value.mustBuy) return@QuotaWatch
        spentPaywall = true
        route = SessionRoute.PAYWALL
    }
    BackHandler(enabled = route != SessionRoute.REMOTE, onBack = modes::back)
    WatchFromChat(active, modes)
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
            SessionRoute.REMOTE -> Box(Modifier.fillMaxSize()) {
                ShowingComputer(active.target.hostId ?: (session.phase as? SessionPhase.Ready)?.hostId) { RemoteWithCover(remote, active, session.phase, hostName, onDisconnect) }
                BackToChat(active, modes, openHub)
            }
            SessionRoute.PAYWALL -> SessionPaywall(billing, plan.collectAsState().value, relayAllowance, spentPaywall, modes::back)
            SessionRoute.PICKER -> {
                val prefs by devicePrefs.prefs.collectAsState()
                ModePicker(
                    modes.available,
                    (session.phase as? SessionPhase.Ready)?.hostName,
                    asksEveryTime = prefs.asksHowToUse,
                    onAsksChange = { asks -> devicePrefs.update { it.copy(asksHowToUse = asks) } },
                    onPick = modes::choose,
                )
            }
            SessionRoute.DOCK -> RemoteDock(remote, favourites, onShowScreen = { modes.choose(SessionMode.SCREEN) }, onChangeMode = modes::ask)
        }
    }
    SessionPairingOverlay(active, session.phase, hostName, onDisconnect)
}

@Composable
private fun rememberRemoteModel(
    active: ActiveSession,
    picture: SurfacePicture,
    settings: SettingsStore,
    devicePrefs: DevicePreferences,
    macros: MacroStore,
    usageStore: KeyValueStore,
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
            hostId = active.target.hostId,
            privacyMode = active.privacy,
            picture = picture,
            scope = scope,
            quality = ControllerQualityPort(active.controller, settings, scope),
            prefs = devicePrefs,
            macros = macros,
            applicationUsage = active.target.hostId?.let { ApplicationUsage(usageStore, it) },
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
private fun SessionPaywall(billing: PlayBilling, plan: PlanStanding, relayAllowance: RelayAllowanceTracker, spent: Boolean, onDismiss: () -> Unit) {
    val context = LocalContext.current
    PaywallRoute(
        billing = StorePaywallBilling(billing) { context.findActivity() },
        allowance = relayAllowance.allowance,
        reason = if (spent) PaywallReason.RelayTimeSpent else PaywallReason.Upgrade,
        plan = plan,
        startsWithAllowanceNotice = false,
        onDismiss = onDismiss,
    )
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
        port = remember(chat, active.controller.preview, active.controller.routinesOffered) {
            val reachable = active.controller.state.map { it.phase is SessionPhase.Ready }.distinctUntilChanged()
            ChatAgentsPort(chat, active.controller.preview, active.controller.routinesOffered, reachable)
        },
        recents = remember(folderRecents, active.target.hostId) {
            FolderRecents(folderRecents, active.target.hostId.orEmpty())
        },
        tabOrder = remember(folderRecents, active.target.hostId) { ChatTabOrder(folderRecents, active.target.hostId.orEmpty()) },
        declaredAgentIDs = active.controller.declaredAgentIDs,
        draftStore = drafts,
        guideStore = guideStore,
        clock = clock,
        attachments = attachments,
        openSelected = active.hubRequest == HubRequest.CHAT,
        onOpenedSelected = { active.hubRequest = null },
    )
}

@Composable
internal fun FilesScreen(active: ActiveSession, onBack: () -> Unit, hosted: Boolean = false, picksToSave: Boolean = false) {
    val browser = active.controller.files
    if (browser == null) {
        Unavailable(R.string.session_unavailable_files)
        return
    }
    val port = rememberFileBrowsing(active, browser)
    FilesRoute(port = port, onBack = onBack, hosted = hosted, picksToSave = picksToSave, plain = rememberPlainBrowsing(active))
}

@Composable
private fun Unavailable(textRes: Int) {
    Box(modifier = Modifier.fillMaxSize().padding(24.dp), contentAlignment = Alignment.Center) {
        Text(text = stringResource(textRes), style = MaterialTheme.typography.bodyMedium, color = PeeringColors.muted)
    }
}
