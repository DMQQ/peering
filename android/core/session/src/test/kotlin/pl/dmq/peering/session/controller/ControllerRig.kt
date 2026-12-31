package pl.dmq.peering.session.controller

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.test.TestCoroutineScheduler
import pl.dmq.peering.session.flows.ScriptedPairingHost
import pl.dmq.peering.session.flows.TestSchedulerClock
import pl.dmq.peering.session.history.SessionHistory
import pl.dmq.peering.session.path.PhoneAddresses
import pl.dmq.peering.session.ports.DiscoveredHost
import pl.dmq.peering.session.ports.Discovery
import pl.dmq.peering.session.ports.PeerAddress
import pl.dmq.peering.session.testing.FakeDatagramTransport
import pl.dmq.peering.session.testing.FakeIdentity
import pl.dmq.peering.session.testing.FakePinStore
import pl.dmq.peering.session.relay.RelayEntitlement
import pl.dmq.peering.session.testing.FakeSignalling
import pl.dmq.peering.session.testing.FakeVideoSink
import pl.dmq.peering.session.testing.FixedRandom

/**
 * A [SessionController] wired to fakes: the [mac] answers on every control connection the controller opens, the relay
 * is a [FakeSignalling] and a [FakeDatagramTransport], and discovery finds the host on a LAN address.
 */
class ControllerRig(
    scope: CoroutineScope,
    scheduler: TestCoroutineScheduler,
    val target: ConnectTarget,
    val mac: ScriptedMac = ScriptedMac(),
    val pins: FakePinStore = FakePinStore(mapOf(ScriptedPairingHost.HOST_ID to ScriptedPairingHost.HOST_KEY)),
    val entitlement: RelayEntitlement = RelayEntitlement(),
    nobodyDiscovered: Boolean = false,
    discoveryDelayMillis: Long = 0,
    readsWallpaper: Boolean = false,
) {
    val routes = mutableListOf<ControlRoute>()

    /** The phone's interfaces; a test sets them. */
    var phoneAddresses = PhoneAddresses()

    /** Whether discovery lists the host; a test sets it to move the host onto the phone's network. */
    var hostVisible = !nobodyDiscovered

    /** Whether the phone asks apps to save power; a test sets it and calls powerSavingChanged. */
    var powerSaving = false

    /** Where discovery finds the host; a test sets it to move the host to another address. */
    var hostAddress = LAN_ADDRESS

    /** Whether the phone would play the computer's sound; a test sets it and calls soundWantedChanged. */
    var soundWanted = true

    /** When true, starting discovery throws, as NsdManager does with Wi-Fi off. */
    var discoveryFails = false

    /** What the controller reported to its debug log. */
    val logged = mutableListOf<String>()

    /** What the controller sent to the timing port, which a release build also reads. */
    val timed = mutableListOf<String>()
    val remainingReported = mutableListOf<Long>()

    /** The local addresses the controller reported reaching hosts at. */
    val reachedOnLan = mutableMapOf<String, PeerAddress>()

    /** The Tailscale addresses the controller reported reaching hosts at. */
    val reachedOnTailnet = mutableMapOf<String, PeerAddress>()

    /** The wallpapers each host sent, as the controller reported them. */
    val wallpapers = mutableMapOf<String, ByteArray>()

    /** The addresses each host announced, as the controller reported them. */
    val announced = mutableMapOf<String, List<String>>()

    /** What the phone knows now about the target it was given, as the app reads it at each dial. */
    var targetNow: (ConnectTarget) -> ConnectTarget = { it }

    /** The routes dialled for control connections: every one except the picture lane. */
    val controlRoutes: List<ControlRoute> get() = routes.filter { it !is ControlRoute.Video }

    /** When false, every control connection attempt fails, as it does when the Mac is off the network. */
    var reachable = true

    /** Direct addresses that answer with a refusal, as a stale advertised port does. */
    val refusing = mutableSetOf<PeerAddress>()

    /** Whether the plan lets a relayed picture go past Medium. */
    var unlimitedRelay = false

    /** When false, a picture connection cannot be opened, as when the host refuses it. */
    var videoReachable = true

    /** The key the picture connection presents; a test sets another to stand for a spoofed address. */
    var videoPeerKey: ByteArray = ScriptedPairingHost.HOST_KEY

    /** The picture connections opened so far, in order. */
    val videoConnections = mutableListOf<ScriptedVideoConnection>()
    val sink = FakeVideoSink()
    val signalling = FakeSignalling()
    val datagrams = FakeDatagramTransport()
    val history = SessionHistory()
    val downloads = mutableMapOf<Long, ByteArray>()
    val clock = TestSchedulerClock(scheduler)

    val ports = SessionPorts(
        identity = FakeIdentity(CLIENT_ID),
        clientName = CLIENT_NAME,
        pins = pins,
        random = FixedRandom(1),
        clock = clock,
        control = ControlConnector { route ->
            routes += route
            if (route is ControlRoute.Video) {
                check(videoReachable) { "the picture connection is refused" }
                return@ControlConnector ScriptedVideoConnection(videoPeerKey).also { videoConnections += it }
            }
            check(reachable) { "the host is not reachable" }
            if (route is ControlRoute.Direct && route.address in refusing) throw java.net.ConnectException("refused")
            mac.newConnection()
        },
        discovery = object : Discovery {
            override fun hosts(): Flow<DiscoveredHost> = if (discoveryFails) {
                flow { throw java.io.IOException("NSD discovery failed with code 0") }
            } else if (!hostVisible) {
                flow { awaitCancellation() }
            } else {
                flow {
                    delay(discoveryDelayMillis)
                    emit(DiscoveredHost(ScriptedPairingHost.HOST_ID, HOST_NAME, protocolVersion = 1, address = hostAddress))
                }
            }
        },
        sink = sink,
        downloads = DownloadWriter { offset, bytes -> downloads[offset] = bytes },
        relay = RelayPorts(signalling, datagrams, onRemainingSeconds = { remainingReported += it }) { entitlement },
        quality = object : QualitySource {
            override fun choice(): QualityChoice = QualityChoice.Automatic

            override fun unlimitedRelay(): Boolean = unlimitedRelay

            override fun powerSaving(): Boolean = powerSaving
        },
        log = { logged += it },
        timing = { timed += it },
        lanReached = { hostId, address -> reachedOnLan[hostId] = address },
        tailnetReached = { hostId, address -> reachedOnTailnet[hostId] = address },
        currentTarget = { given -> targetNow(given) },
        readsWallpaper = readsWallpaper,
        soundWanted = { soundWanted },
        wallpaperReceived = { hostId, jpeg -> wallpapers[hostId] = jpeg },
        hostAnnounced = { hostId, addresses -> announced[hostId] = addresses },
        phoneAddresses = { phoneAddresses },
    )

    val controller = SessionController(scope, target, ports, history)

    companion object {
        const val CLIENT_ID = "11111111-2222-4333-8444-555555555555"
        const val CLIENT_NAME = "Phone"
        const val HOST_NAME = "Studio"
        val LAN_ADDRESS = PeerAddress("192.0.2.10", 7000)
    }
}
