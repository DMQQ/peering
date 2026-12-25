@file:OptIn(ExperimentalCoroutinesApi::class)

package pl.dmq.peering.session.controller

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.flows.ScriptedPairingHost
import pl.dmq.peering.session.history.SessionRecord
import pl.dmq.peering.session.path.InterfaceAddress
import pl.dmq.peering.session.path.PathKind
import pl.dmq.peering.session.path.PhoneAddresses
import pl.dmq.peering.session.ports.PeerAddress
import pl.dmq.peering.session.relay.DirectPathState
import pl.dmq.peering.wire.ClientHello
import pl.dmq.peering.wire.DirectCandidates
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MessageKind
import pl.dmq.peering.wire.QualityTier
import pl.dmq.peering.wire.RelayClientMessage
import pl.dmq.peering.wire.RelayServerMessage
import pl.dmq.peering.wire.ServerHello
import pl.dmq.peering.wire.WireJson

/** A relayed QUIC session against the scripted Mac, moved onto a straight path and back without a second dial. */
class DirectQuicPathSessionTest {
    private val macLan = PeerAddress("192.168.1.20", 51515)

    @Test
    fun theHelloOffersToProbeAndThePhoneAnnouncesItsIpv6Addresses() = runTest {
        val rig = relayRig()
        rig.phoneAddresses = PhoneAddresses(listOf(InterfaceAddress("rmnet0", "2001:db8::7"), InterfaceAddress("wlan0", "192.168.1.5")))
        connect(rig)

        val frames = rig.mac.connections.single().phoneFrames
        val hello = frames.first { it.kind == MessageKind.ClientHello }
        assertEquals(true, WireJson.decodeFromString(ClientHello.serializer(), hello.payload.decodeToString()).supportsDirectCandidates)
        val announced = frames.single { it.kind == MessageKind.DirectCandidates }
        val addresses = WireJson.decodeFromString(DirectCandidates.serializer(), announced.payload.decodeToString()).addresses
        assertEquals(listOf("2001:db8:0:0:0:0:0:7:40000"), addresses)
    }

    @Test
    fun aMacOnThisNetworkIsMovedToAndShownWhileTheSessionStillCountsAsRelayed() = runTest {
        val rig = relayRig()
        connect(rig)

        moveToLan(rig)

        val state = rig.controller.state.value
        assertEquals(PathKind.LAN, state.movedPath)
        assertEquals(DirectPathState.Open(macLan), state.directPath)
        assertEquals(SessionRecord.Path.RELAY, (state.phase as SessionPhase.Ready).path)
        assertEquals(QualityTier.MEDIUM, state.qualityCeiling)
        assertEquals("no second connection", 1, rig.mac.connections.size)
    }

    @Test
    fun aDirectPathThatGoesSilentFallsBackToTheRelayOnTheSameConnection() = runTest {
        val rig = relayRig()
        connect(rig)
        val paths = moveToLan(rig)

        paths.silence = 2.0
        paths.turn(3.0)
        publish()

        assertEquals(PathKind.RELAY, rig.controller.state.value.movedPath)
        assertTrue(paths.done.containsAll(listOf("bind", "migrate 198.51.100.1")))
        assertEquals(1, rig.mac.connections.size)
        assertTrue(rig.controller.state.value.phase is SessionPhase.Ready)
    }

    @Test
    fun aMoveTheMacNeverAnswersReplacesTheSession() = runTest {
        val rig = relayRig()
        connect(rig)
        rig.mac.answersPings = false

        moveToLan(rig)
        advanceTimeBy(2_600)
        runCurrent()

        assertTrue(rig.mac.connections.first().closed)
    }

    @Test
    fun theRelayIsAskedWhereTheMacIsAndItsAddressIsKnockedOnAndEchoed() = runTest {
        val rig = relayRig()
        connect(rig)
        val paths = checkNotNull(rig.mac.connections.single().directPaths)
        rig.signalling.reply(RelayServerMessage.PeerAddress("203.0.113.9", 40_100))

        paths.turn(0.0)
        settle()
        paths.turn(0.25)
        settle()

        assertTrue(rig.signalling.sent.any { it is RelayClientMessage.RequestPeerAddress })
        assertTrue(paths.done.containsAll(listOf("knock 203.0.113.9", "echo 203.0.113.9")))
        assertEquals(DirectPathState.Probing(PeerAddress("203.0.113.9", 40_100)), rig.controller.state.value.directPath)
    }

    @Test
    fun aNetworkChangeTakesANewRelayRouteOnTheSameConnection() = runTest {
        val rig = relayRig()
        connect(rig)
        val paths = moveToLan(rig)
        grant(rig, token = 9)

        rig.controller.networkChanged()
        paths.turn(1.0)
        settle()
        paths.turn(1.25)
        paths.validates(checkNotNull(paths.relay))
        publish()

        assertArrayEquals(ByteArray(16) { 9 }, paths.relayToken)
        assertEquals("new socket", paths.done.first { it == "new socket" })
        assertEquals("probe 198.51.100.2", paths.done.last { it.startsWith("probe") })
        assertEquals(PathKind.RELAY, rig.controller.state.value.movedPath)
        assertEquals("no new session was dialled", 1, rig.mac.connections.size)
        assertEquals(0, rig.mac.connections.single().networkFollows)
    }

    @Test
    fun aMacComingIntoViewDoesNotRedialAQuicSessionWhichMovesThereItself() = runTest {
        val rig = ControllerRig(
            backgroundScope,
            testScheduler,
            ConnectTarget.Paired(ScriptedPairingHost.HOST_ID, discovered = null, remembered = null, relayAllowed = true),
            mac = ScriptedMac(quic = true, movable = true),
            nobodyDiscovered = true,
        )
        grant(rig, token = 1)
        rig.controller.connect()
        advanceTimeBy(4_000)
        runCurrent()

        rig.hostVisible = true
        rig.controller.networkChanged()
        advanceTimeBy(5_000)
        runCurrent()

        assertEquals(SessionRecord.Path.RELAY, (rig.controller.state.value.phase as SessionPhase.Ready).path)
        assertTrue(rig.controlRoutes.none { it is ControlRoute.Direct })
    }

    @Test
    fun aLocalSessionIsNeverDriven() = runTest {
        val rig = ControllerRig(
            backgroundScope,
            testScheduler,
            ConnectTarget.Lan(ControllerRig.LAN_ADDRESS, ScriptedPairingHost.HOST_ID),
            mac = ScriptedMac(quic = true, movable = true),
        )
        connect(rig)
        val paths = checkNotNull(rig.mac.connections.single().directPaths)
        paths.turn(0.0)

        assertTrue(paths.done.isEmpty())
        rig.controller.networkChanged()
        settle()
        assertEquals(1, rig.mac.connections.single().networkFollows)
        assertFalse("new socket" in paths.done)
    }

    /** Past the link's next tick, which publishes what changed. */
    private fun TestScope.publish() {
        advanceTimeBy(300)
        runCurrent()
    }

    private fun TestScope.relayRig(): ControllerRig = ControllerRig(
        backgroundScope,
        testScheduler,
        ConnectTarget.Relay(ScriptedPairingHost.HOST_ID),
        mac = ScriptedMac(declare = { it.copy(acceptsClientCandidates = true) }, quic = true, movable = true),
    )

    private suspend fun TestScope.connect(rig: ControllerRig) {
        if (rig.target is ConnectTarget.Relay) grant(rig, token = 1)
        rig.controller.connect()
        settle()
    }

    private suspend fun TestScope.moveToLan(rig: ControllerRig): ScriptedPaths {
        val connection = rig.mac.connections.single()
        val paths = checkNotNull(connection.directPaths)
        val announced = WireJson.encodeToString(DirectCandidates.serializer(), DirectCandidates(listOf("192.168.1.20:51515")))
        connection.deliver(Frame(MessageKind.DirectCandidates, announced.toByteArray()))
        settle()
        paths.turn(0.0)
        paths.answers(macLan, 0.1)
        paths.validates(macLan)
        publish()
        return paths
    }

    private fun grant(rig: ControllerRig, token: Int) {
        rig.signalling.reply(
            RelayServerMessage.SessionReady(
                controlHost = "control.example",
                controlPort = 4431,
                videoHost = "video.example",
                videoPort = 4500,
                controlToken = pl.dmq.peering.wire.Token(ByteArray(16) { 1 }),
                videoToken = pl.dmq.peering.wire.Token(ByteArray(16) { token.toByte() }),
            ),
        )
    }
}
