package pl.dmq.peering.ui

import android.animation.ValueAnimator
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.delay
import pl.dmq.peering.R
import pl.dmq.peering.feature.connect.ConnectPresenter
import pl.dmq.peering.feature.connect.MacCard
import pl.dmq.peering.feature.connect.MacPresence
import pl.dmq.peering.feature.connect.SHORTCUTS_HEIGHT
import pl.dmq.peering.feature.pairing.LocalRemoteAccess
import pl.dmq.peering.feature.stage.CardLift
import pl.dmq.peering.feature.stage.LocalCardLift
import pl.dmq.peering.feature.stage.MacGrowFromCard
import pl.dmq.peering.feature.whatsnew.WhatsNewHost
import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.session.ports.PeerAddress
import pl.dmq.peering.testing.ConnectBridge
import pl.dmq.peering.ui.kit.computer.ShowingComputer
import pl.dmq.peering.ui.kit.motionTransition
import pl.dmq.peering.ui.kit.rememberMotionDistances
import pl.dmq.peering.ui.kit.stageMotion
import pl.dmq.peering.ui.nav.HideNavigationBar
import pl.dmq.peering.ui.wiring.ActiveSession

/** The Connect tab: first run, then the hosts, pairing, and the session a connect opened. */
@Composable
internal fun ConnectTab(wiring: FeatureWiring) {
    val scope = rememberCoroutineScope()
    val active by wiring.holder.active.collectAsState()
    val flow = rememberConnectFlow(wiring)
    val connect = rememberConnectPresenter(wiring, scope, flow)
    ConnectEffects(wiring, flow, active)
    LaunchResumeEffect(wiring, flow)
    WhatsNewHost(wiring.whatsNew, finishedFirstRun = wiring.firstRun.isComplete())
    val connectState by connect.state.collectAsState()
    SideEffect { wiring.lastConnectState = connectState }
    connectState.listing.nearby.forEach { row -> row.name?.let { flow.hostNames[row.id] = it } }
    val firstConnection = connectState.loaded && !flow.firstConnectionDismissed && connectState.listing.paired.isEmpty()
    val session = active
    val presenting = flow.pairing
    // Once the picture has been up, a failure is told on the home screen rather than on the session's.
    val phase = session?.controller?.state?.collectAsState()?.value?.phase
    val stage = flow.stage(firstConnection, session?.takeUnless { phase is SessionPhase.Failed && it.coverFinished })
    if (stage.fullScreen || presenting != null) HideNavigationBar()
    ConnectBridge(
        stage = stage.name,
        onboarding = flow.onboarding,
        connect = connect,
        trusted = wiring.trusted,
        scope = scope,
        resetTour = { wiring.firstRun.reset(); flow.onboarding = true },
        skipTour = { wiring.firstRun.markComplete(); flow.onboarding = false },
        disconnect = { flow.showingSession = false; wiring.holder.end() },
        setPlan = wiring.planOverride::choose,
    )
    val distances = rememberMotionDistances()
    val devicePrefs by wiring.devicePrefs.prefs.collectAsState()
    CompositionLocalProvider(LocalCardLift provides flow.lift, LocalRemoteAccess provides devicePrefs.allowsRelay) {
        AnimatedContent(
            targetState = stage,
            modifier = Modifier.fillMaxSize(),
            transitionSpec = {
                val lift = flow.lift.current
                when {
                    lift == null -> motionTransition(stageMotion(initialState.depth, initialState.live, targetState.depth, targetState.live), distances)
                    lift.returning -> EnterTransition.None togetherWith ExitTransition.None
                    // What is under the growing card stays put until the card covers it.
                    else -> fadeIn(tween(1, delayMillis = LIFT_MS)) togetherWith fadeOut(tween(1, delayMillis = LIFT_MS))
                }
            },
            label = "connectStage",
        ) { shown ->
            ConnectStageContent(shown, wiring, flow, connect, connectState, presenting, session)
        }
    }
    CardLiftOverlay(flow.lift, wiring)
}

/** Puts back the computer that was open when the app went away, under its connecting screen. */
@Composable
private fun LaunchResumeEffect(wiring: FeatureWiring, flow: ConnectFlow) {
    LaunchedEffect(wiring) {
        if (wiring.launchResumed || flow.onboarding) return@LaunchedEffect
        wiring.launchResumed = true
        if (wiring.holder.active.value != null) return@LaunchedEffect
        val hostId = wiring.launchResume.hostToResume(wiring.pins.hostIds()) ?: return@LaunchedEffect
        // Discovery has had no time yet, and without it a Mac on this network would be dialled over the relay.
        if (wiring.discovery.addressOf(hostId) == null) delay(LOCAL_GRACE_MS)
        if (!wiring.connectOrResume(hostId, mayWait = false)) return@LaunchedEffect
        val session = wiring.holder.active.value ?: return@LaunchedEffect
        flow.showingSession = true
        delay(LAUNCH_HOLD_MS)
        // A dead computer must not hold the app on a loading screen.
        val phase = session.controller.state.value.phase
        if (phase !is SessionPhase.Ready && phase !is SessionPhase.Failed) flow.showingSession = false
    }
}

private const val LOCAL_GRACE_MS = 900L
private const val LAUNCH_HOLD_MS = 12_000L

/** With animations off there is no travel: the connecting screen only fades in. */
private fun ConnectFlow.openCard(wiring: FeatureWiring, hostId: String) {
    if (ValueAnimator.areAnimatorsEnabled()) lift.open(hostId, wiring.displayName(hostId) ?: hostId)
}

@Composable
private fun CardLiftOverlay(lift: CardLift, wiring: FeatureWiring) {
    val current = lift.current ?: return
    val wallpaper = remember(current.hostId) { wiring.wallpapers.cached(current.hostId) }
    ShowingComputer(current.hostId) {
        MacGrowFromCard(current, wallpaper, onDone = lift::done) {
            MacCard(current.hostId, current.name, stringResource(R.string.mac_connecting), MacPresence.Online, footerHeight = SHORTCUTS_HEIGHT, showsMac = false)
        }
    }
}

private const val LIFT_MS = 450

@Composable
private fun rememberConnectPresenter(wiring: FeatureWiring, scope: CoroutineScope, flow: ConnectFlow): ConnectPresenter =
    remember(wiring, scope) {
        ConnectPresenter(
            hosts = wiring.discovery,
            presence = wiring.presence,
            qrSource = wiring.qrSource,
            onConnect = { hostId ->
                if (wiring.connectOrResume(hostId)) {
                    flow.openCard(wiring, hostId)
                    flow.showingSession = true
                }
            },
            onConnectVia = { hostId, via ->
                flow.openCard(wiring, hostId)
                wiring.connectPairedVia(hostId, via)
                flow.showingSession = true
            },
            onPair = { hostId ->
                wiring.startPairing(hostId)?.let { flow.beginPairing(wiring, scope, it, flow.hostNames[hostId]) }
                flow.scanning = null
            },
            onWake = { hostId -> wiring.wakeHost(hostId) },
            onConnectAddress = { address ->
                wiring.startPairingByAddress(PeerAddress(address.host, address.port))?.let { flow.beginPairing(wiring, scope, it, null) }
            },
            scope = scope,
            network = wiring.network,
            initial = wiring.lastConnectState,
        )
    }

@Composable
private fun ConnectEffects(wiring: FeatureWiring, flow: ConnectFlow, active: ActiveSession?) {
    LaunchedEffect(wiring) {
        wiring.pendingSessionView.collect { requested ->
            if (requested) {
                flow.showingSession = true
                wiring.pendingSessionView.value = false
            }
        }
    }
    DisposableEffect(wiring) {
        wiring.presence.setShown(true)
        onDispose { wiring.presence.setShown(false) }
    }
    // The holder runs one session; once another replaces the one being paired, its screen has nothing left to show.
    LaunchedEffect(active) {
        if (flow.pairing != null && active !== flow.pairingSession) flow.pairing = null
    }
}
