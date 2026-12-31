@file:OptIn(ExperimentalCoroutinesApi::class)

package pl.dmq.peering.session.controller

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.async
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.flows.ScriptedPairingHost
import pl.dmq.peering.wire.MessageKind
import pl.dmq.peering.wire.TerminalRequest

/** Forgetting a computer asks it to unpair this phone: over the session that is open, or over a connection made for that alone. */
class ForgetSessionTest {
    private val hostId = ScriptedPairingHost.HOST_ID
    private val hostKey = ScriptedPairingHost.HOST_KEY

    private fun TestScope.rig(mac: ScriptedMac) =
        ControllerRig(backgroundScope, testScheduler, ConnectTarget.Lan(ControllerRig.LAN_ADDRESS, hostId), mac)

    private fun unpairingMac() = ScriptedMac(declare = { it.copy(unpairsOnRequest = true) })

    private fun ControllerRig.quietForget() =
        QuietForget(ports.identity, ports.random, ports.control) { ControllerRig.CLIENT_NAME }

    private fun ScriptedMac.clearedPushTokens() = connections.last().phoneFrames.ofKind(MessageKind.TerminalRequest)
        .map { TerminalRequest.parse(it.payload.decodeToString()) }
        .filter { it == TerminalRequest.RegisterPushToken("") }

    @Test
    fun anOpenSessionAsksTheComputerToUnpairAndOnlyThenCloses() = runTest {
        val mac = unpairingMac()
        val rig = rig(mac)
        rig.controller.connect()
        settle()

        val told = backgroundScope.async { rig.controller.disconnectForgetting() }
        advanceTimeBy(200)
        runCurrent()
        assertEquals(1, mac.connections.single().phoneFrames.ofKind(MessageKind.Unpair).size)
        assertFalse(mac.connections.single().closed)

        advanceTimeBy(200)
        runCurrent()
        assertTrue(told.await())
        assertTrue(mac.connections.single().closed)
        assertEquals(SessionPhase.Ended, rig.controller.state.value.phase)
    }

    @Test
    fun aComputerThatUnpairsAndHangsUpIsNotDialledAgain() = runTest {
        val mac = unpairingMac().apply { dropsOn = MessageKind.Unpair }
        val rig = rig(mac)
        rig.controller.connect()
        settle()

        val told = backgroundScope.async { rig.controller.disconnectForgetting() }
        advanceTimeBy(30_000)
        runCurrent()

        assertTrue(told.await())
        assertEquals(1, mac.connections.size)
        assertEquals(SessionPhase.Ended, rig.controller.state.value.phase)
    }

    @Test
    fun anOlderComputerIsToldOnlyToForgetThePushToken() = runTest {
        val mac = ScriptedMac()
        val rig = rig(mac)
        rig.controller.connect()
        settle()

        val told = backgroundScope.async { rig.controller.disconnectForgetting() }
        advanceTimeBy(400)
        runCurrent()

        assertTrue(told.await())
        assertEquals(0, mac.connections.single().phoneFrames.ofKind(MessageKind.Unpair).size)
        assertEquals(1, mac.clearedPushTokens().size)
    }

    @Test
    fun aSessionThatIsNotReadyReportsThatTheComputerWasNotTold() = runTest {
        val mac = unpairingMac().apply { silentOn = MessageKind.ClientHello }
        val rig = rig(mac)
        rig.controller.connect()
        settle()

        assertFalse(rig.controller.disconnectForgetting())
        runCurrent()
        assertEquals(SessionPhase.Ended, rig.controller.state.value.phase)
    }

    @Test
    fun aQuietConnectionAsksForNothingButTheUnpairing() = runTest {
        val mac = unpairingMac()
        val rig = rig(mac)

        assertTrue(rig.quietForget().tell(hostId, hostKey, ControllerRig.LAN_ADDRESS))

        val connection = mac.connections.single()
        assertEquals(
            listOf(MessageKind.ConnectionRole, MessageKind.ClientHello, MessageKind.Unpair),
            connection.phoneFrames.map { it.kind },
        )
        assertTrue(connection.closed)
    }

    @Test
    fun aComputerThatAlreadyForgotThePhoneIsNotPairedWithAgain() = runTest {
        val mac = ScriptedMac(declare = { it.copy(unpairsOnRequest = true) }, alreadyPaired = false)

        assertFalse(rig(mac).quietForget().tell(hostId, hostKey, ControllerRig.LAN_ADDRESS))

        assertEquals(0, mac.connections.single().phoneFrames.ofKind(MessageKind.Unpair).size)
        assertTrue(mac.connections.single().closed)
    }

    @Test
    fun anotherComputerAtTheAddressIsToldNothing() = runTest {
        val mac = unpairingMac()

        assertFalse(rig(mac).quietForget().tell(hostId, ByteArray(hostKey.size) { 9 }, ControllerRig.LAN_ADDRESS))

        assertEquals(0, mac.connections.single().phoneFrames.size)
    }

    @Test
    fun aComputerThatNeverGreetsIsLeftAfterTenSeconds() = runTest {
        val mac = unpairingMac().apply { silentOn = MessageKind.ClientHello }

        val told = rig(mac).quietForget().tell(hostId, hostKey, ControllerRig.LAN_ADDRESS)

        assertFalse(told)
        assertEquals(10_000L, testScheduler.currentTime)
        assertTrue(mac.connections.single().closed)
    }

    @Test
    fun aComputerThatDoesNotAnswerStaysUntold() = runTest {
        val rig = rig(unpairingMac()).apply { reachable = false }

        assertFalse(rig.quietForget().tell(hostId, hostKey, ControllerRig.LAN_ADDRESS))
    }
}
