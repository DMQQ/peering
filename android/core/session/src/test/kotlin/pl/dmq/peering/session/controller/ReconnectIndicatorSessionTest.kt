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
import pl.dmq.peering.wire.EncodedVideoFrame
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MessageKind
import pl.dmq.peering.wire.VideoCodec
import pl.dmq.peering.wire.VideoStreamConfig
import pl.dmq.peering.wire.VideoTimestamp
import pl.dmq.peering.wire.WireJson

class ReconnectIndicatorSessionTest {
    private fun TestScope.rig(mac: ScriptedMac) = ControllerRig(
        backgroundScope,
        testScheduler,
        ConnectTarget.Lan(ControllerRig.LAN_ADDRESS, ScriptedPairingHost.HOST_ID),
        mac,
    )

    private fun showPicture(mac: ScriptedMac, seed: Int) {
        val connection = mac.connections.last()
        val config = VideoStreamConfig("display-1", VideoCodec.H264, 1_920, 1_080, listOf("Z0IAHo="))
        connection.deliver(Frame(MessageKind.VideoConfig, WireJson.encodeToString(VideoStreamConfig.serializer(), config).toByteArray(Charsets.UTF_8)))
        val frame = EncodedVideoFrame(true, 1_920, 1_080, VideoTimestamp(seed.toLong(), 90_000), ByteArray(200) { seed.toByte() })
        connection.deliver(Frame(MessageKind.VideoFrame, frame.encode()))
    }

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
    fun afterARedialTheCardComesDownAtTheHoldOnceTheNewLinkShowsAPicture() = runTest {
        val mac = ScriptedMac(quic = true)
        val rig = rig(mac)
        rig.controller.connect()
        passSeconds(2.0)
        repeat(3) { showPicture(mac, it) }
        mac.answersPings = false
        passSeconds(6.5)
        assertTrue(rig.controller.state.value.recovery != null)

        mac.answersPings = true
        passSeconds(1.5)
        showPicture(mac, 9)
        val answeredAt = rig.controller.state.value.recovery
        passSeconds(0.9)

        assertTrue("card was up while the link redialled: $answeredAt", answeredAt != null)
        assertNull(rig.controller.state.value.recovery)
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
