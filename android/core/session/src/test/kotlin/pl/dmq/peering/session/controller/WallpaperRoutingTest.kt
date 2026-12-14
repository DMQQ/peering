@file:OptIn(ExperimentalCoroutinesApi::class)

package pl.dmq.peering.session.controller

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.connection.LivenessMonitor
import pl.dmq.peering.session.connection.SessionCommands
import pl.dmq.peering.session.flows.ScriptedPairingHost
import pl.dmq.peering.session.ports.Clock
import pl.dmq.peering.session.ports.PeerAddress
import pl.dmq.peering.session.testing.FakeVideoSink
import pl.dmq.peering.session.video.SourceSelection
import pl.dmq.peering.session.video.VideoLanes
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MessageKind
import pl.dmq.peering.wire.ServerHello

class WallpaperRoutingTest {
    private val clock = object : Clock {
        override fun monotonicSeconds() = 0.0

        override fun unixSeconds() = 0L
    }

    private fun router(readsWallpaper: Boolean) = FrameRouter(
        liveness = LivenessMonitor(clock),
        commands = SessionCommands(ServerHello(serverID = "s", hostName = "h", protocolVersion = 21, alreadyPaired = true)),
        lanes = VideoLanes(FakeVideoSink(), clock, PeerAddress("relay", 1), ByteArray(16)),
        selection = SourceSelection(),
        agent = null,
        files = null,
        terminals = null,
        readsWallpaper = readsWallpaper,
    )

    private val jpeg = byteArrayOf(0xFF.toByte(), 0xD8.toByte(), 1, 2, 3)

    @Test
    fun aWallpaperIsReadOnlyWhenTheHelloAskedForIt() {
        val frame = Frame(MessageKind.Wallpaper, jpeg)

        assertTrue(router(readsWallpaper = false).route(frame).isEmpty())
        val events = router(readsWallpaper = true).route(frame)
        assertArrayEquals(jpeg, (events.single() as SessionEvent.HostWallpaper).jpeg)
    }

    @Test
    fun anEmptyOrOversizedWallpaperIsDropped() {
        val router = router(readsWallpaper = true)

        assertTrue(router.route(Frame(MessageKind.Wallpaper, ByteArray(0))).isEmpty())
        assertTrue(router.route(Frame(MessageKind.Wallpaper, ByteArray(MAX_WALLPAPER_BYTES + 1))).isEmpty())
    }

    @Test
    fun aSessionThatAsksSaysSoInItsHelloAndHandsTheWallpaperToThePorts() = runTest {
        val mac = ScriptedMac()
        val rig = ControllerRig(
            backgroundScope, testScheduler,
            ConnectTarget.Lan(ControllerRig.LAN_ADDRESS, ScriptedPairingHost.HOST_ID), mac, readsWallpaper = true,
        )
        rig.controller.connect()
        advanceTimeBy(1_000)
        runCurrent()
        assertEquals(true, mac.connections.single().phoneFrames.clientHellos().single().readsWallpaper)

        mac.connections.single().deliver(Frame(MessageKind.Wallpaper, jpeg))
        runCurrent()

        assertArrayEquals(jpeg, rig.wallpapers[ScriptedPairingHost.HOST_ID])
    }

    @Test
    fun aSessionThatDoesNotAskLeavesItOutOfTheHello() = runTest {
        val mac = ScriptedMac()
        val rig = ControllerRig(backgroundScope, testScheduler, ConnectTarget.Lan(ControllerRig.LAN_ADDRESS, ScriptedPairingHost.HOST_ID), mac)
        rig.controller.connect()
        advanceTimeBy(1_000)
        runCurrent()

        assertNull(mac.connections.single().phoneFrames.clientHellos().single().readsWallpaper)
    }
}
