@file:OptIn(ExperimentalCoroutinesApi::class)

package pl.dmq.peering.session.controller

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import pl.dmq.peering.session.flows.ScriptedPairingHost
import pl.dmq.peering.session.history.SessionRecord
import pl.dmq.peering.wire.MessageKind
import kotlin.time.Duration.Companion.milliseconds

class LanKeepAliveTest {
    private fun TestScope.connect(quic: Boolean): ControllerRig {
        val rig = ControllerRig(
            backgroundScope,
            testScheduler,
            ConnectTarget.Lan(ControllerRig.LAN_ADDRESS, ScriptedPairingHost.HOST_ID),
            ScriptedMac(quic = quic),
        )
        rig.controller.connect()
        advanceTimeBy(100)
        runCurrent()
        return rig
    }

    @Test
    fun onlyAQuicSessionOnTheLocalNetworkKeepsTheRadioAwake() {
        assertEquals(150.milliseconds, LanKeepAlive.interval(quic = true, path = SessionRecord.Path.LAN))
        assertNull(LanKeepAlive.interval(quic = false, path = SessionRecord.Path.LAN))
        assertNull(LanKeepAlive.interval(quic = true, path = SessionRecord.Path.RELAY))
    }

    @Test
    fun aQuicLanSessionSendsSevenKeepAlivesInASecondAndStillOnePing() = runTest {
        val rig = connect(quic = true)
        val connection = rig.mac.connections.single()
        val keptBefore = connection.keepAlives
        val pingsBefore = connection.phoneFrames.ofKind(MessageKind.Ping).size

        advanceTimeBy(1_050)
        runCurrent()

        assertEquals(7, connection.keepAlives - keptBefore)
        assertEquals(1, connection.phoneFrames.ofKind(MessageKind.Ping).size - pingsBefore)
    }

    @Test
    fun aTlsSessionSendsNone() = runTest {
        val rig = connect(quic = false)

        advanceTimeBy(1_000)
        runCurrent()

        assertEquals(0, rig.mac.connections.single().keepAlives)
    }
}
