@file:OptIn(ExperimentalCoroutinesApi::class)

package pl.dmq.peering.session.controller

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.flows.ScriptedPairingHost
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MessageKind

class PathPingSessionTest {
    private fun TestScope.rig(mac: ScriptedMac) = ControllerRig(
        backgroundScope,
        testScheduler,
        ConnectTarget.Lan(ControllerRig.LAN_ADDRESS, ScriptedPairingHost.HOST_ID),
        mac,
    )

    private suspend fun TestScope.passSeconds(seconds: Double) {
        advanceTimeBy((seconds * 1000).toLong())
        runCurrent()
    }

    @Test
    fun aHostThatAnswersPathPingsIsAskedOverQuicEachSecond() = runTest {
        val mac = ScriptedMac(quic = true, declare = { it.copy(answersPathPings = true) })
        rig(mac).controller.connect()
        passSeconds(3.5)

        assertTrue(2 <= mac.connections.single().pathPings.size)
    }

    @Test
    fun aHostThatDoesNotAnswerPathPingsIsNeverSentOne() = runTest {
        val mac = ScriptedMac(quic = true)
        rig(mac).controller.connect()
        passSeconds(3.5)

        assertEquals(0, mac.connections.single().pathPings.size)
    }

    @Test
    fun pathPongsKeepALinkWhoseControlPingsGoUnansweredForAWhileAfterTheDefaultLimit() = runTest {
        val mac = ScriptedMac(quic = true, declare = { it.copy(answersPathPings = true) })
        val rig = rig(mac)
        rig.controller.connect()
        passSeconds(2.5)

        mac.answersPings = false
        repeat(7) {
            passSeconds(1.0)
            mac.connections.single().deliver(Frame(MessageKind.PathPong, byteArrayOf(1)))
        }

        assertEquals(1, mac.connections.size)
        assertTrue(rig.controller.state.value.phase is SessionPhase.Ready)
    }

    @Test
    fun withoutPathPongsTheSameQuietEndsTheLink() = runTest {
        val mac = ScriptedMac(quic = true, declare = { it.copy(answersPathPings = true) })
        val rig = rig(mac)
        rig.controller.connect()
        passSeconds(2.5)

        mac.answersPings = false
        passSeconds(7.0)

        assertTrue(2 <= mac.connections.size)
    }

    @Test
    fun pathPongsDoNotHideAControlStreamThatStaysSilentPastTheCeiling() = runTest {
        val mac = ScriptedMac(quic = true, declare = { it.copy(answersPathPings = true) })
        val rig = rig(mac)
        rig.controller.connect()
        passSeconds(2.5)

        mac.answersPings = false
        repeat(10) {
            passSeconds(1.0)
            mac.connections.last().deliver(Frame(MessageKind.PathPong, byteArrayOf(1)))
        }

        assertTrue(2 <= mac.connections.size)
    }
}
