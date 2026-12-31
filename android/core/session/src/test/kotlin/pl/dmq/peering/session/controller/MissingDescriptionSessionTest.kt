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
import pl.dmq.peering.session.video.VideoConfigWatch
import pl.dmq.peering.wire.EncodedVideoFrame
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MessageKind
import pl.dmq.peering.wire.SetVideoEnabled
import pl.dmq.peering.wire.VideoCodec
import pl.dmq.peering.wire.VideoStreamConfig
import pl.dmq.peering.wire.VideoTimestamp
import pl.dmq.peering.wire.WireJson

class MissingDescriptionSessionTest {
    private val description = Frame(
        MessageKind.VideoConfig,
        WireJson.encodeToString(
            VideoStreamConfig.serializer(),
            VideoStreamConfig(sourceID = "display-1", codec = VideoCodec.H264, pixelWidth = 640, pixelHeight = 480, parameterSets = listOf("Z0IAHo=")),
        ).toByteArray(),
    )
    private val picture = Frame(
        MessageKind.VideoFrame,
        EncodedVideoFrame(isKeyframe = true, pixelWidth = 640, pixelHeight = 480, presentationTime = VideoTimestamp(90, 90), data = byteArrayOf(9, 8, 7)).encode(),
    )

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
    fun aHostThatAnswersAndNeverDescribesTheStreamIsAskedThreeTimesThenTheSessionEndsSayingSo() = runTest {
        val mac = ScriptedMac(quic = true)
        val rig = rig(mac)
        rig.controller.connect()
        passSeconds(0.1)

        passSeconds(VideoConfigWatch.PATIENCE_SECONDS - 1)
        assertTrue("a computer that is only slow was dropped", rig.controller.state.value.phase is SessionPhase.Ready)

        passSeconds(60.0)
        assertEquals(SessionPhase.Failed(SessionFailure.PictureNeverStarted, canRetry = true), rig.controller.state.value.phase)
        assertEquals(1, mac.connections.size)
        assertEquals(3, mac.pauseResumeAsks())
    }

    @Test
    fun aHostThatDescribesItsStreamAfterTwentySecondsKeepsItsOneConnection() = runTest {
        val mac = ScriptedMac(quic = true)
        val rig = rig(mac)
        rig.controller.connect()
        passSeconds(20.0)

        mac.connections.single().deliver(description)
        mac.connections.single().deliver(picture)
        passSeconds(100.0)

        assertEquals(1, mac.connections.size)
        assertEquals(PictureState.Live, rig.controller.state.value.picture)
        assertEquals(2, mac.pauseResumeAsks())
    }

    @Test
    fun picturesThatComeWithNoDescriptionAreRedialledAfterTwoQuickAsks() = runTest {
        val mac = ScriptedMac(quic = true)
        val rig = rig(mac)
        rig.controller.connect()
        passSeconds(0.1)
        mac.connections.single().deliver(picture)

        passSeconds(11.0)
        assertEquals(1, mac.connections.size)
        passSeconds(2.0)

        assertEquals(2, mac.connections.size)
        assertEquals(2, mac.pauseResumeAsks())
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
