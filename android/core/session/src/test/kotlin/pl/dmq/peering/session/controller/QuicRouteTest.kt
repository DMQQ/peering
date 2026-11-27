@file:OptIn(ExperimentalCoroutinesApi::class)

package pl.dmq.peering.session.controller

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.flows.ScriptedPairingHost
import pl.dmq.peering.session.history.SessionRecord
import pl.dmq.peering.session.ports.PeerAddress
import pl.dmq.peering.wire.EncodedVideoFrame
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MessageKind
import pl.dmq.peering.wire.RelayServerMessage
import pl.dmq.peering.wire.Token
import pl.dmq.peering.wire.VideoCodec
import pl.dmq.peering.wire.VideoStreamConfig
import pl.dmq.peering.wire.VideoTimestamp
import pl.dmq.peering.wire.WireJson

/** A session over QUIC carries everything on its one connection: nothing else is opened beside it. */
class QuicRouteTest {
    @Test
    fun aLocalSessionOverQuicOpensNoSecondConnectionForThePicture() = runTest {
        val rig = lanRig()

        rig.controller.connect()
        settle()

        assertEquals(listOf<ControlRoute>(ControlRoute.Direct(ControllerRig.LAN_ADDRESS)), rig.routes)
        assertTrue(rig.videoConnections.isEmpty())
        assertTrue(rig.controller.state.value.phase is SessionPhase.Ready)
    }

    @Test
    fun aPictureOnTheQuicConnectionReachesTheDecoderAndMakesThePictureLive() = runTest {
        val rig = lanRig()
        rig.controller.connect()
        settle()

        val connection = rig.mac.connections.single()
        connection.deliver(Frame(MessageKind.VideoConfig, configPayload()))
        connection.deliver(Frame(MessageKind.VideoFrame, framePayload(seed = 5, size = 700)))
        settle()

        assertEquals(1, rig.sink.configs.size)
        assertArrayEquals(ByteArray(700) { 5 }, rig.sink.frames.single().data)
        assertEquals(PictureState.Live, rig.controller.state.value.picture)
    }

    @Test
    fun aRelayedSessionOverQuicAsksForNoVideoKeyAndOpensNoDatagramLane() = runTest {
        val rig = relayRig()
        grantSession(rig)

        rig.controller.connect()
        settle()
        advanceTimeBy(5_000)
        runCurrent()

        val connection = rig.mac.connections.single()
        assertTrue(connection.phoneFrames.none { it.kind == MessageKind.VideoKeyRequest })
        assertTrue("nothing went out the relay's datagram lane", rig.datagrams.sent.isEmpty())
        assertTrue(connection.phoneFrames.none { it.kind == MessageKind.VideoTransport })
        assertEquals(SessionRecord.Path.RELAY, (rig.controller.state.value.phase as SessionPhase.Ready).path)
    }

    @Test
    fun theRelayedRouteCarriesTheRelaysVideoAddressAndTokenForQuicToDial() = runTest {
        val rig = relayRig()
        grantSession(rig)

        rig.controller.connect()
        settle()

        val relayed = rig.routes.single() as ControlRoute.Relayed
        assertEquals(VIDEO_PEER, relayed.video)
        assertArrayEquals(VIDEO_TOKEN, relayed.videoToken)
    }

    @Test
    fun aRelayedPictureOnTheQuicConnectionGoesLiveWithoutAnyLane() = runTest {
        val rig = relayRig()
        grantSession(rig)
        rig.controller.connect()
        settle()

        val connection = rig.mac.connections.single()
        connection.deliver(Frame(MessageKind.VideoConfig, configPayload()))
        connection.deliver(Frame(MessageKind.VideoFrame, framePayload(seed = 8, size = 400)))
        settle()

        assertEquals(PictureState.Live, rig.controller.state.value.picture)
    }

    @Test
    fun aStalledPictureOnQuicIsAskedForAKeyframeByPausingAndResumingLikeARelayedOne() = runTest {
        val rig = lanRig()
        rig.controller.connect()
        settle()
        val before = rig.mac.connections.single().phoneFrames.size

        rig.controller.retryPicture()
        settle()

        val commands = rig.mac.connections.single().phoneFrames.drop(before).filter { it.kind == MessageKind.Command }
        assertEquals("a pause and a resume", 2, commands.size)
    }

    @Test
    fun aNetworkChangeAsksALiveQuicConnectionToFollowTheNetworkInsteadOfDialingAgain() = runTest {
        val rig = lanRig()
        rig.controller.connect()
        settle()

        rig.controller.networkChanged()
        settle()

        assertEquals(1, rig.mac.connections.single().networkFollows)
        assertEquals("no second connection was dialled", 1, rig.mac.connections.size)
        assertTrue(rig.controller.state.value.phase is SessionPhase.Ready)
    }

    @Test
    fun aNetworkChangeOnAConnectionThatCannotMoveLeavesItToTheUsualReconnect() = runTest {
        val rig = ControllerRig(backgroundScope, testScheduler, ConnectTarget.Lan(ControllerRig.LAN_ADDRESS, ScriptedPairingHost.HOST_ID))
        rig.controller.connect()
        settle()

        rig.controller.networkChanged()
        settle()

        assertEquals("it was asked, and answered that it cannot", 1, rig.mac.connections.single().networkFollows)
        assertEquals("nothing else was dialled", 1, rig.mac.connections.size)
        assertTrue(rig.controller.state.value.phase is SessionPhase.Ready)
    }

    private fun TestScope.lanRig(): ControllerRig =
        ControllerRig(backgroundScope, testScheduler, ConnectTarget.Lan(ControllerRig.LAN_ADDRESS, ScriptedPairingHost.HOST_ID), mac = ScriptedMac(quic = true))

    private fun TestScope.relayRig(): ControllerRig =
        ControllerRig(backgroundScope, testScheduler, ConnectTarget.Relay(ScriptedPairingHost.HOST_ID), mac = ScriptedMac(quic = true))

    private fun grantSession(rig: ControllerRig) {
        rig.signalling.reply(
            RelayServerMessage.SessionReady(
                controlHost = "control.example",
                controlPort = 4431,
                videoHost = VIDEO_PEER.host,
                videoPort = VIDEO_PEER.port,
                controlToken = Token(ByteArray(Token.SIZE) { 1 }),
                videoToken = Token(VIDEO_TOKEN),
            ),
        )
    }

    private fun configPayload(): ByteArray = WireJson.encodeToString(
        VideoStreamConfig.serializer(),
        VideoStreamConfig(sourceID = "display-1", codec = VideoCodec.H264, pixelWidth = 1_920, pixelHeight = 1_080, parameterSets = listOf("Z0IAHo=")),
    ).toByteArray(Charsets.UTF_8)

    private fun framePayload(seed: Int, size: Int): ByteArray = EncodedVideoFrame(
        isKeyframe = true,
        pixelWidth = 1_920,
        pixelHeight = 1_080,
        presentationTime = VideoTimestamp(seed.toLong(), 90_000),
        data = ByteArray(size) { seed.toByte() },
    ).encode()

    private companion object {
        val VIDEO_PEER = PeerAddress("video.example", 4500)
        val VIDEO_TOKEN = ByteArray(16) { 0x42 }
    }
}
