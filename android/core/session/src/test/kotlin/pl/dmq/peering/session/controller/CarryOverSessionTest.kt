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
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.flows.ScriptedPairingHost
import pl.dmq.peering.session.history.SessionRecord
import pl.dmq.peering.session.path.PathKind
import pl.dmq.peering.session.ports.PathInUse
import pl.dmq.peering.session.ports.PathReading
import pl.dmq.peering.session.ports.PeerAddress
import pl.dmq.peering.wire.MessageKind
import pl.dmq.peering.wire.RelayClientMessage
import pl.dmq.peering.wire.RelayServerMessage
import pl.dmq.peering.wire.SetStreamQuality

/** A QUIC session dialled straight to the scripted Mac and carried onto the relay on the connection it has. */
class CarryOverSessionTest {
    private val newRelay = PeerAddress("198.51.100.2", 4500)

    private fun TestScope.directRig(relayAllowed: Boolean = true, tailnet: PeerAddress? = null) = ControllerRig(
        backgroundScope,
        testScheduler,
        ConnectTarget.Paired(
            ScriptedPairingHost.HOST_ID,
            discovered = ControllerRig.LAN_ADDRESS.takeIf { tailnet == null },
            remembered = null,
            relayAllowed = relayAllowed,
            tailnet = tailnet,
        ),
        mac = ScriptedMac(quic = true, movable = true),
        nobodyDiscovered = true,
    )

    /** Connected, answered for ten seconds, so the session has settled. */
    private suspend fun TestScope.connected(rig: ControllerRig): ScriptedPaths {
        rig.controller.connect()
        pass(10.0)
        assertTrue(rig.controller.state.value.phase is SessionPhase.Ready)
        return rig.paths
    }

    private fun TestScope.pass(seconds: Double) {
        advanceTimeBy((seconds * 1000).toLong())
        runCurrent()
    }

    private val ControllerRig.routeRequests get() = signalling.sent.count { it is RelayClientMessage.ConnectToHost }

    private val ControllerRig.now get() = clock.monotonicSeconds()

    private val ControllerRig.readyPath get() = (controller.state.value.phase as SessionPhase.Ready).path

    /** The new route validates: the connection moves onto it. */
    private fun TestScope.reachRelay(rig: ControllerRig) {
        rig.paths.turn(rig.now)
        assertEquals("probe ${newRelay.host}", rig.paths.done.last { it.startsWith("probe") })
        rig.paths.validates(newRelay)
        pass(0.3)
    }

    @Test
    fun aSessionWhoseLanGoesSilentIsCarriedOntoTheRelayWithoutASecondConnection() = runTest {
        val rig = directRig()
        val paths = connected(rig)
        rig.grantRoute(token = 9)

        rig.mac.answersPings = false
        pass(2.8)
        assertEquals(1, rig.routeRequests)
        reachRelay(rig)
        rig.mac.answersPings = true
        pass(10.0)

        assertArrayEquals(ByteArray(16) { 9 }, paths.relayToken)
        assertEquals(PathKind.RELAY, rig.controller.state.value.movedPath)
        assertEquals("its time is relay time from here", SessionRecord.Path.RELAY, rig.readyPath)
        assertEquals(SessionRecord.Path.RELAY, rig.history.records.single().path)
        assertEquals(1, rig.mac.connections.size)
        assertEquals("nothing was asked for again", 1, rig.routeRequests)
    }

    @Test
    fun theReconnectingNoticeStaysUpFromTheSilenceUntilTheComputerAnswersThroughTheRelay() = runTest {
        val rig = directRig()
        connected(rig)
        assertNull(rig.controller.state.value.recovery)
        rig.grantRoute(token = 9)

        rig.mac.answersPings = false
        pass(2.8)
        assertTrue(rig.controller.state.value.recovery != null)
        reachRelay(rig)
        assertTrue(rig.controller.state.value.recovery != null)
        rig.mac.answersPings = true
        pass(10.0)

        assertNull(rig.controller.state.value.recovery)
    }

    @Test
    fun thePathThatWentSilentIsNotReturnedToOnItsFirstAnswers() = runTest {
        val rig = directRig()
        val paths = connected(rig)
        announce(rig, macLan)
        paths.pathInUse = PathInUse(macLan, roundTripSeconds = 0.004)
        rig.grantRoute(token = 9)
        rig.mac.answersPings = false
        pass(2.8)
        reachRelay(rig)
        rig.mac.answersPings = true

        repeat(20) {
            pass(0.25)
            paths.answers(macLan, rig.now)
        }

        assertFalse("probe ${macLan.host}" in paths.done)
        assertEquals(PathKind.RELAY, rig.controller.state.value.movedPath)
    }

    @Test
    fun aNetworkChangeCarriesTheSessionAtOnceAndAnAnsweringLanTakesItBack() = runTest {
        val rig = directRig()
        val paths = connected(rig)
        announce(rig, macLan)
        rig.grantRoute(token = 9)

        rig.controller.networkChanged()
        settle()
        assertEquals("the old path is tried from the new network too", 1, rig.mac.connections.single().networkFollows)
        reachRelay(rig)
        paths.turn(rig.now)
        paths.answers(macLan, rig.now)
        assertTrue("probe ${macLan.host}" in paths.done)
        paths.validates(macLan)
        pass(5.0)

        assertEquals(PathKind.LAN, rig.controller.state.value.movedPath)
        assertEquals("the relay still counts it", SessionRecord.Path.RELAY, rig.readyPath)
        assertEquals(1, rig.mac.connections.size)
    }

    @Test
    fun aRelayThatGivesNoRouteLeavesAWorkingSessionAlone() = runTest {
        val rig = directRig()
        connected(rig)
        rig.signalling.reply(RelayServerMessage.HostOffline(ScriptedPairingHost.HOST_ID))

        rig.controller.networkChanged()
        pass(8.0)

        assertEquals(1, rig.routeRequests)
        assertEquals(SessionRecord.Path.LAN, rig.readyPath)
        assertEquals(1, rig.mac.connections.size)
    }

    @Test
    fun aSilentSessionTheRelayHasNoRouteForIsEndedAndTheRelayAskedOnce() = runTest {
        val rig = directRig()
        connected(rig)
        rig.signalling.reply(RelayServerMessage.HostOffline(ScriptedPairingHost.HOST_ID))
        rig.mac.answersPings = false

        pass(5.0)
        assertEquals(1, rig.routeRequests)
        pass(5.0)

        assertTrue(rig.mac.connections.first().closed)
    }

    @Test
    fun aRelayAllowanceSpentIsNotAskedForAgainInTheSameSession() = runTest {
        val rig = directRig()
        connected(rig)
        rig.signalling.reply(RelayServerMessage.Error("quotaExceeded", "relay allowance exhausted for this period"))

        rig.controller.networkChanged()
        pass(1.0)
        rig.controller.networkChanged()
        pass(1.0)

        assertEquals(1, rig.routeRequests)
    }

    @Test
    fun aRouteAskedForAsTheNetworkMovedIsAskedForAgainOnTheNewOne() = runTest {
        val rig = directRig()
        val paths = connected(rig)
        rig.mac.answersPings = false
        pass(2.8)
        assertEquals(1, rig.routeRequests)

        rig.controller.networkChanged()
        rig.signalling.reply(RelayServerMessage.Error("internal", "the old network went"))
        rig.grantRoute(token = 9)
        settle()
        paths.turn(rig.now)

        assertEquals(2, rig.routeRequests)
        assertArrayEquals(ByteArray(16) { 9 }, paths.relayToken)
    }

    @Test
    fun aSessionTheRelayMayNotCarryIsNeverMoved() = runTest {
        val rig = directRig(relayAllowed = false)
        val paths = connected(rig)
        rig.controller.networkChanged()
        settle()
        rig.mac.answersPings = false
        pass(8.0)

        assertEquals(0, rig.routeRequests)
        assertNull(paths.relayToken)
        assertTrue(rig.mac.connections.first().closed)
    }

    @Test
    fun aSessionTheMacForgotWhileTheAppWasAwayIsNotMoved() = runTest {
        val rig = directRig()
        connected(rig)
        rig.controller.clientBackgrounded(true)
        rig.mac.answersPings = false
        pass(5.0)
        rig.controller.clientBackgrounded(false)
        pass(1.5)

        assertEquals(0, rig.routeRequests)
        assertTrue("replaced without waiting out the silence limit", rig.mac.connections.first().closed)
    }

    @Test
    fun everyReturnAsksTheMacAtOnceAndAnAnswerKeepsTheSession() = runTest {
        val rig = directRig()
        connected(rig)
        rig.controller.clientBackgrounded(true)
        pass(5.5)
        val asked = { rig.mac.connections.single().phoneFrames.count { it.kind == MessageKind.Ping } }
        val before = asked()
        rig.controller.clientBackgrounded(false)
        runCurrent()

        assertEquals("the next ping by the clock is half a second away", before + 1, asked())
        pass(10.0)
        assertEquals(1, rig.mac.connections.size)
        assertFalse(rig.mac.connections.single().closed)
    }

    @Test
    fun aMacGoneFromEveryPathIsGivenUpWithinElevenSeconds() = runTest {
        val rig = directRig()
        connected(rig)
        rig.grantRoute(token = 9)
        rig.mac.answersPings = false

        repeat(44) {
            pass(0.25)
            rig.paths.turn(rig.now)
        }

        assertTrue(rig.mac.connections.first().closed)
    }

    @Test
    fun aCarryTheMacNeverAnswersIsReplacedByAFreshDial() = runTest {
        val rig = directRig()
        connected(rig)
        rig.grantRoute(token = 9)
        rig.mac.answersPings = false
        pass(2.8)
        reachRelay(rig)
        pass(1.3)

        assertTrue(rig.mac.connections.first().closed)
    }

    @Test
    fun aSlowPathThatStillDeliversPacketsIsNotLeft() = runTest {
        val rig = directRig()
        connected(rig)
        rig.mac.connections.single().pathReading = PathReading(quietForSeconds = 0.26, roundTripSeconds = 0.219)
        rig.mac.answersPings = false

        pass(3.7)
        assertEquals(0, rig.routeRequests)
        pass(1.5)
        assertEquals("kept until the longest wait any path gets", 1, rig.routeRequests)
    }

    @Test
    fun aSessionDialledOverTailscaleIsCarriedToo() = runTest {
        val rig = directRig(tailnet = PeerAddress("100.64.0.7", 51515))
        connected(rig)
        assertEquals(SessionRecord.Path.LAN, rig.readyPath)
        rig.grantRoute(token = 9)
        rig.mac.answersPings = false
        // A pong at the very instant the move begins would count as its answer.
        pass(0.5)
        rig.controller.networkChanged()
        settle()
        reachRelay(rig)
        pass(1.3)

        assertEquals(1, rig.routeRequests)
        assertTrue("the move had to be answered", rig.mac.connections.first().closed)
    }

    @Test
    fun automaticQualityChosenAfterTheCarryStartsAsARelayedSessionDoes() = runTest {
        val rig = directRig()
        rig.unlimitedRelay = true
        connected(rig)
        rig.grantRoute(token = 9)
        rig.mac.answersPings = false
        pass(2.8)
        reachRelay(rig)
        rig.mac.answersPings = true
        pass(10.0)

        rig.controller.setQuality(QualityChoice.Automatic)
        pass(0.5)

        val rates = rig.mac.connections.single().phoneFrames.commands().filterIsInstance<SetStreamQuality>().map { it.bitrateKbps }
        assertEquals("8 Mbps, where the local network starts at 20", 8_000, rates.last())
    }
}
