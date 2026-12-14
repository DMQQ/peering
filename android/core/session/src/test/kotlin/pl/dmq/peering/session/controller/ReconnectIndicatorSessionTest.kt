@file:OptIn(ExperimentalCoroutinesApi::class)

package pl.dmq.peering.session.controller

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.flows.ScriptedPairingHost
import pl.dmq.peering.session.recovery.LinkRecoveryIndicator.Stage

class ReconnectIndicatorSessionTest {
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
    fun aHealthySessionRaisesNothing() = runTest {
        val rig = rig(ScriptedMac())
        rig.controller.connect()

        passSeconds(10.0)

        assertNull(rig.controller.state.value.recovery)
    }

    @Test
    fun aHostThatNeverAnswersRaisesTheCardAtTheFirstAnswerGraceAndRedialsWithItUp() = runTest {
        val mac = ScriptedMac()
        mac.answersPings = false
        val rig = rig(mac)
        rig.controller.connect()

        passSeconds(3.5)
        assertNull("inside the first answer grace", rig.controller.state.value.recovery)
        passSeconds(1.5)
        assertEquals(Stage.WaitingForHost, rig.controller.state.value.recovery)

        passSeconds(1.5)
        assertTrue(rig.controller.state.value.recovery is Stage.Redialling)
    }

    @Test
    fun theCardComesDownOnceTheRedialedHostAnswersAndTheLinkStaysHealthy() = runTest {
        val mac = ScriptedMac()
        mac.answersPings = false
        val rig = rig(mac)
        rig.controller.connect()
        passSeconds(6.5)
        mac.answersPings = true

        passSeconds(10.0)

        assertNull(rig.controller.state.value.recovery)
        assertTrue(rig.controller.state.value.phase is SessionPhase.Ready)
    }

    @Test
    fun aSessionThePersonEndsTakesTheCardDown() = runTest {
        val mac = ScriptedMac()
        mac.answersPings = false
        val rig = rig(mac)
        rig.controller.connect()
        passSeconds(5.5)

        rig.controller.disconnect()
        passSeconds(0.5)

        assertNull(rig.controller.state.value.recovery)
    }
}
