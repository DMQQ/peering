@file:OptIn(ExperimentalCoroutinesApi::class)

package pl.dmq.peering.session.controller

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.session.flows.ScriptedPairingHost
import pl.dmq.peering.session.video.VideoConfigWatch
import pl.dmq.peering.wire.SetVideoEnabled

class MissingDescriptionSessionTest {
    private fun TestScope.rig(mac: ScriptedMac) = ControllerRig(
        backgroundScope,
        testScheduler,
        ConnectTarget.Lan(ControllerRig.LAN_ADDRESS, ScriptedPairingHost.HOST_ID),
        mac,
    )

    private fun ScriptedMac.pauseResumeAsks(): Int =
        connections.first().phoneFrames.commands().filterIsInstance<SetVideoEnabled>().count { !it.enabled }

    private suspend fun TestScope.passSeconds(seconds: Double) {
        advanceTimeBy((seconds * 1000).toLong())
        runCurrent()
    }

    @Test
    fun aReadySessionThatNeverGetsADescriptionAsksTheHostToSendThePictureAgain() = runTest {
        val mac = ScriptedMac()
        val rig = rig(mac)
        rig.controller.connect()
        passSeconds(0.1)

        passSeconds(VideoConfigWatch.WAIT_BEFORE_ASKING_SECONDS + 0.5)

        assertEquals(1, mac.pauseResumeAsks())
        assertEquals(
            listOf(SetVideoEnabled(false), SetVideoEnabled(true)),
            mac.connections.first().phoneFrames.commands().filterIsInstance<SetVideoEnabled>(),
        )
    }

    @Test
    fun theAskingStopsAfterTheAllowedAsks() = runTest {
        val mac = ScriptedMac()
        val rig = rig(mac)
        rig.controller.connect()
        passSeconds(0.1)

        passSeconds(VideoConfigWatch.WAIT_BEFORE_ASKING_SECONDS * 4)

        assertEquals(VideoConfigWatch.ASKS_ALLOWED, rig.timed.count { it.contains("no stream description") })
    }

    @Test
    fun aHostThatNeverDescribesTheStreamIsRedialledAfterTheAsks() = runTest {
        val mac = ScriptedMac(quic = true)
        val rig = rig(mac)
        rig.controller.connect()
        passSeconds(0.1)

        passSeconds(VideoConfigWatch.WAIT_BEFORE_ASKING_SECONDS * VideoConfigWatch.ASKS_ALLOWED + VideoConfigWatch.WAIT_BEFORE_REDIALLING_SECONDS + 1)

        assertEquals(2, mac.connections.size)
    }

    @Test
    fun aLocalSessionWhosePictureLaneIsStillTryingIsNotRedialledForTheMissingDescription() = runTest {
        val mac = ScriptedMac()
        val rig = rig(mac)
        rig.controller.connect()
        passSeconds(0.1)

        passSeconds(20.0)

        assertEquals(1, mac.connections.size)
    }

    @Test
    fun aNetworkChangeAfterThePersonHungUpLeavesTheSessionEnded() = runTest {
        val mac = ScriptedMac()
        val rig = rig(mac)
        rig.controller.connect()
        passSeconds(0.1)
        rig.controller.disconnect()
        passSeconds(0.1)

        rig.controller.networkChanged()
        passSeconds(5.0)

        assertEquals(SessionPhase.Ended, rig.controller.state.value.phase)
        assertEquals(1, mac.connections.size)
    }

    @Test
    fun aPictureThePersonPausedIsNotAskedFor() = runTest {
        val mac = ScriptedMac()
        val rig = rig(mac)
        rig.controller.connect()
        passSeconds(0.1)
        rig.controller.setPictureEnabled(false)

        passSeconds(VideoConfigWatch.WAIT_BEFORE_ASKING_SECONDS * 3)

        assertEquals(1, mac.pauseResumeAsks())
    }
}
