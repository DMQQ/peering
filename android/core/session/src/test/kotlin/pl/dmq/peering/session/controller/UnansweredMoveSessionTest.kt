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
import pl.dmq.peering.session.connection.CarryOverPolicy
import pl.dmq.peering.session.flows.ScriptedPairingHost

class UnansweredMoveSessionTest {
    private fun TestScope.quicRig(mac: ScriptedMac) = ControllerRig(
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
    fun aConnectionThatMovedAndWasNeverAnsweredIsReplacedLongBeforeTheSilenceLimit() = runTest {
        val mac = ScriptedMac(quic = true)
        val rig = quicRig(mac)
        rig.controller.connect()
        passSeconds(2.5)

        mac.answersPings = false
        rig.controller.networkChanged()
        passSeconds(CarryOverPolicy.ANSWER_AFTER_MOVE_SECONDS + 1.2)

        assertTrue(2 <= mac.connections.size)
    }

    @Test
    fun aMoveTheHostAnswersKeepsTheSession() = runTest {
        val mac = ScriptedMac(quic = true)
        val rig = quicRig(mac)
        rig.controller.connect()
        passSeconds(2.5)

        rig.controller.networkChanged()
        passSeconds(5.0)

        assertEquals(1, mac.connections.size)
        assertTrue(rig.controller.state.value.phase is SessionPhase.Ready)
    }
}
