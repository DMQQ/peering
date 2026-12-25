package pl.dmq.peering.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.key
import pl.dmq.peering.feature.remote.LocalDockLayout
import pl.dmq.peering.feature.remote.LocalScreenHints
import pl.dmq.peering.feature.remote.LocalSessionTabs
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.flow.first
import pl.dmq.peering.R
import pl.dmq.peering.feature.connect.AddingMac
import pl.dmq.peering.feature.connect.ConnectPresenter
import pl.dmq.peering.feature.connect.ConnectRoute
import pl.dmq.peering.feature.connect.ConnectUiState
import pl.dmq.peering.feature.connect.FirstConnectionRoute
import pl.dmq.peering.feature.connect.rememberConnectActions
import pl.dmq.peering.feature.onboarding.OnboardingRoute
import pl.dmq.peering.feature.pairing.PairingCodePresenter
import pl.dmq.peering.feature.pairing.PairingCodeRoute
import pl.dmq.peering.feature.scan.CameraQrSource
import pl.dmq.peering.feature.scan.QrScannerRoute
import pl.dmq.peering.feature.scan.ScanOutcome
import pl.dmq.peering.feature.scan.hostIdScanOutcome
import pl.dmq.peering.session.connection.FailureReason
import pl.dmq.peering.session.controller.PictureState
import pl.dmq.peering.session.controller.SessionFailure
import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.ui.kit.ReadableWidth
import pl.dmq.peering.ui.nav.SessionScreens
import pl.dmq.peering.ui.wiring.ActiveSession
import pl.dmq.peering.ui.wiring.StorePaywallBilling
import pl.dmq.peering.ui.wiring.findActivity
import pl.dmq.peering.ui.wiring.rememberAppProtection

/** The screen of one [ConnectStage]. [presenting] and [session] are what the tab saw when it composed, so a stage that is animating out keeps them. */
@Composable
internal fun ConnectStageContent(
    shown: ConnectStage,
    wiring: FeatureWiring,
    flow: ConnectFlow,
    connect: ConnectPresenter,
    connectState: ConnectUiState,
    presenting: PairingCodePresenter?,
    session: ActiveSession?,
) {
    val context = LocalContext.current
    when (shown) {
        ConnectStage.Scanner -> QrScannerRoute(
            onCode = { text -> scanned(flow.scanning, text, wiring.qrSource, presenting) },
            onClose = { flow.scanning = null },
            title = stringResource(R.string.scan_mac_title),
            notACode = stringResource(if (flow.scanning == ScanPurpose.ConfirmCode) R.string.scan_not_pairing_mac else R.string.scan_not_mac),
        )
        ConnectStage.Onboarding -> ReadableWidth {
            OnboardingRoute(
                store = wiring.firstRun,
                billing = remember(wiring) { StorePaywallBilling(wiring.billing) { context.findActivity() } },
                requiresPurchase = (wiring.planOverride.hasPlan ?: wiring.billing.hasPlan.collectAsState().value) != true,
                onFinished = {
                    flow.onboarding = false
                    flow.firstConnectionDismissed = wiring.firstRun.isGuideDismissed()
                },
            )
        }
        ConnectStage.Pairing -> presenting?.let { current ->
            ReadableWidth {
                PairingCodeRoute(
                    presenter = current,
                    onFinished = { finishPairing(wiring, flow, current, session) },
                    onScanRequested = { flow.scanning = ScanPurpose.ConfirmCode },
                    hostName = flow.pairingHostName,
                )
            }
        }
        ConnectStage.Session -> session?.let { current -> key(current) { SessionStage(wiring, flow, current) } }
        ConnectStage.FirstConnection -> ReadableWidth {
            FirstConnectionRoute(
                state = connectState,
                actions = rememberConnectActions(connect) { flow.scanning = ScanPurpose.FindMac },
                pairing = presenting,
                onSkip = {
                    wiring.firstRun.dismissGuide()
                    flow.firstConnectionDismissed = true
                    flow.addingMac = false
                },
                onPairingFinished = { finishPairing(wiring, flow, presenting, session) },
                onScanCodeRequested = { flow.scanning = ScanPurpose.ConfirmCode },
                hostName = flow.pairingHostName,
                awaitPicture = {
                    session?.controller?.state?.first { it.picture == PictureState.Live || it.picture == PictureState.Fallback }
                },
                adding = if (flow.addingMac) AddingMac { flow.addingMac = false } else null,
            )
        }
        ConnectStage.Hosts -> ReadableWidth(max = 640.dp) {
            ConnectRoute(
                presenter = connect,
                home = rememberConnectHome(wiring, flow),
                protection = rememberAppProtection(),
                onScanRequested = { flow.scanning = ScanPurpose.FindMac },
            )
        }
    }
}

@Composable
private fun SessionStage(wiring: FeatureWiring, flow: ConnectFlow, current: ActiveSession) {
    OpenPendingTool(wiring, current)
    CompositionLocalProvider(
        LocalDockLayout provides wiring.dockLayouts,
        LocalScreenHints provides wiring.screenHints,
        LocalSessionTabs provides rememberSessionTabs(wiring),
    ) {
        SessionScreens(
            active = current,
            picture = wiring.picture,
            settings = wiring.settings,
            devicePrefs = wiring.devicePrefs,
            macros = wiring.macros,
            billing = wiring.billing,
            relayAllowance = wiring.relayAllowance,
            modeMemory = wiring.sessionModes,
            favouritesStore = wiring.applicationFavourites,
            hostName = current.target.hostId?.let(wiring::displayName),
            onClose = { flow.showingSession = false },
            onDisconnect = {
                if (!current.coverFinished) flow.lift.giveBack(current.target.hostId)
                flow.showingSession = false
                wiring.pendingTool = null
                // A computer in use keeps its card, which is where taking over is offered.
                val failed = current.controller.state.value.phase as? SessionPhase.Failed
                if ((failed?.reason as? SessionFailure.Handshake)?.reason != FailureReason.AnotherDevice) {
                    wiring.holder.acknowledgeFailure()
                }
                wiring.holder.end()
            },
        )
    }
}

/** Ends the session that was being paired unless the pairing asked to keep it, in which case it opens as the session. */
private fun finishPairing(wiring: FeatureWiring, flow: ConnectFlow, finished: PairingCodePresenter?, active: ActiveSession?) {
    if (finished?.state?.value?.keepsConnection == true) {
        flow.showingSession = true
        flow.addingMac = false
    } else if (active === flow.pairingSession) {
        active?.let(wiring.holder::close)
    }
    flow.pairing = null
}

private fun scanned(
    purpose: ScanPurpose?,
    text: String,
    qrSource: CameraQrSource,
    pairing: PairingCodePresenter?,
): ScanOutcome = when {
    purpose == ScanPurpose.ConfirmCode && pairing != null -> pairing.confirmScannedCode(text)
    purpose == ScanPurpose.FindMac -> hostIdScanOutcome(text).also { outcome ->
        if (outcome == ScanOutcome.Used) qrSource.offer(text)
    }
    else -> ScanOutcome.NotAPairingCode
}
