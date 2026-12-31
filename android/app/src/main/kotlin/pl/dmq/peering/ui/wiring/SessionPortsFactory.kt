package pl.dmq.peering.ui.wiring

import androidx.compose.runtime.mutableIntStateOf
import android.util.Log
import pl.dmq.peering.session.screen.PhoneStreamChoices
import pl.dmq.peering.DebugLog
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import pl.dmq.peering.SessionFactory
import pl.dmq.peering.platform.net.UdpLane
import pl.dmq.peering.platform.net.followMoves
import pl.dmq.peering.platform.video.codecSupport
import pl.dmq.peering.billing.Billing
import pl.dmq.peering.session.clipboard.ClipboardHistory
import pl.dmq.peering.session.controller.ConnectTarget
import pl.dmq.peering.session.controller.QualitySource
import pl.dmq.peering.session.controller.RelayPorts
import pl.dmq.peering.session.controller.SessionController
import pl.dmq.peering.session.controller.SessionPorts
import pl.dmq.peering.session.tabs.GatedVideoSink
import pl.dmq.peering.session.history.SessionHistory
import pl.dmq.peering.session.hosts.HostAddressBook
import pl.dmq.peering.session.hosts.RememberedLanAddresses
import pl.dmq.peering.session.ports.VideoSink

/** Builds a session controller over the platform objects of the app graph, for one target. */
internal class SessionPortsFactory(
    private val sessions: SessionFactory,
    private val picture: VideoSink,
    private val history: SessionHistory,
    private val quality: QualitySource,
    private val billing: Billing,
    private val lanAddresses: RememberedLanAddresses,
    private val tailnetAddresses: RememberedLanAddresses,
    hotspotAddresses: RememberedLanAddresses,
    private val clipboardHistory: ClipboardHistory,
    private val onRelayRemainingSeconds: (Long) -> Unit,
    private val foreground: Flow<Boolean> = processForeground(),
    private val currentTarget: (ConnectTarget) -> ConnectTarget,
    private val wallpaperReceived: (hostId: String, jpeg: ByteArray) -> Unit,
    private val streamChoices: PhoneStreamChoices,
    private val soundWanted: StateFlow<Boolean>,
    private val agents: AgentPreferences,
    private val deviceName: () -> String,
) : SessionOpener {
    private val hostAddresses = HostAddressBook(tailnetAddresses, hotspotAddresses)

    override fun open(target: ConnectTarget, scope: CoroutineScope): ActiveSession {
        val lane = if (target.mayUseRelay()) UdpLane.bind() else null
        val relay = lane?.let { RelayPorts(sessions.newRelaySignalling(), it, onRelayRemainingSeconds, billing::entitlement) }
        val downloads = SessionDownloads()
        val gate = GatedVideoSink(picture)
        val ports = SessionPorts(
            identity = sessions.identity,
            clientName = deviceName(),
            pins = sessions.pins,
            random = sessions.random,
            clock = sessions.clock,
            control = ControlSockets(sessions.tls, sessions.quic),
            discovery = sessions.discovery,
            sink = gate,
            downloads = downloads,
            relay = relay,
            quality = quality,
            videoCodecs = codecSupport(),
            log = { message -> DebugLog.d(TAG) { message } },
            timing = { line -> Log.i(TIMING_TAG, line) },
            lanReached = { hostId, address ->
                // A Tailscale address typed by hand reaches the host from any network, so it is kept for the tailnet route and not as a local address.
                if (TailnetRange.contains(address.host)) tailnetAddresses.remember(hostId, address) else lanAddresses.remember(hostId, address)
            },
            tailnetReached = tailnetAddresses::remember,
            currentTarget = currentTarget,
            hostAnnounced = { hostId, addresses ->
                // A session saying goodbye to a computer just forgotten may still hear from it.
                if (hostId in sessions.pins.hostIds()) hostAddresses.record(hostId, addresses)
            },
            readsWallpaper = true,
            wallpaperReceived = wallpaperReceived,
            clipboardHistory = clipboardHistory,
            streamChoices = streamChoices,
            soundWanted = { soundWanted.value && gate.isShown },
            readerContext = Dispatchers.Default,
            phoneAddresses = PhoneAddressReader::read,
            acceptsFileOffers = true,
            agentStore = agents.store,
            agentDecisionsOnly = agents.decisionsOnly,
        )
        val controller = SessionController(scope, target, ports, history)
        val networkWatch = sessions.networkChanges.followMoves(scope, controller::networkChanged)
        val retry = ForegroundRetry()
        val returns = mutableIntStateOf(0)
        val foregroundWatch = scope.launch {
            launch { controller.state.map { it.phase }.distinctUntilChanged().collect(retry::onPhase) }
            foreground.collect { inForeground ->
                controller.clientBackgrounded(!inForeground)
                if (retry.onForeground(inForeground, controller.state.value.phase)) {
                    returns.intValue++
                    controller.connect()
                }
            }
        }
        return ActiveSession(target, controller, lane, downloads, networkWatch, foregroundWatch, gate, returns)
    }
}

private const val TAG = "PeeringSession"

/** What `adb logcat -s PeeringTiming` reads: the connect timeline, on release builds too. */
private const val TIMING_TAG = "PeeringTiming"

private fun ConnectTarget.mayUseRelay(): Boolean = this is ConnectTarget.Relay || (this is ConnectTarget.Paired && relayAllowed)
