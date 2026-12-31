package pl.dmq.peering.session.controller

import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.flows.ScriptedPairingHost
import pl.dmq.peering.session.testing.FakePinStore
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.FrameEncoder
import pl.dmq.peering.wire.MessageKind

/** Large frames from the computer, before and after it has proved itself. */
class LargeFramesSessionTest {
    /** The size of what a real computer sends right behind its hello: the catalogue with its thumbnails, the wallpaper. */
    private val wallpaper = Frame(MessageKind.Wallpaper, ByteArray(1_000_000) { 0x57 })
    private val largeFrameHeader = FrameEncoder.encode(wallpaper.kind, wallpaper.payload).copyOf(5)

    private fun TestScope.paired(mac: ScriptedMac) = ControllerRig(
        backgroundScope, testScheduler, ConnectTarget.Lan(ControllerRig.LAN_ADDRESS, ScriptedPairingHost.HOST_ID), mac, readsWallpaper = true,
    )

    private fun TestScope.pairing(mac: ScriptedMac) =
        ControllerRig(backgroundScope, testScheduler, ConnectTarget.Pairing(ScriptedPairingHost.HOST_ID), mac, FakePinStore(), readsWallpaper = true)

    @Test
    fun megabyteFramesInTheReadThatCarriesTheHelloReachTheApp() = runTest {
        val second = Frame(MessageKind.Wallpaper, ByteArray(1_020_000) { 0x58 })
        val rig = paired(ScriptedMac(rightBehind = mapOf(MessageKind.ServerHello to listOf(wallpaper, second))))

        rig.controller.connect()
        settle()

        assertTrue(rig.controller.state.value.phase is SessionPhase.Ready)
        assertArrayEquals(second.payload, rig.wallpapers[ScriptedPairingHost.HOST_ID])
    }

    @Test
    fun aMegabyteFrameInTheReadThatCarriesThePairingResultReachesTheApp() = runTest {
        val rig = pairing(ScriptedMac(alreadyPaired = false, rightBehind = mapOf(MessageKind.PairResult to listOf(wallpaper))))
        rig.controller.connect()
        settle()

        rig.controller.submitPairingCode(checkNotNull(rig.mac.connections.single().host.shownCode))
        settle()

        assertTrue(rig.controller.state.value.phase is SessionPhase.Ready)
        assertArrayEquals(wallpaper.payload, rig.wallpapers[ScriptedPairingHost.HOST_ID])
    }

    @Test
    fun aLargeFrameAheadOfTheHelloIsRefusedOnItsHeader() = runTest {
        val rig = paired(ScriptedMac().apply { silentOn = MessageKind.ClientHello })
        rig.controller.connect()
        settle()

        rig.mac.connections.single().deliverBytes(largeFrameHeader)
        settle()

        assertEquals(SessionFailure.MalformedFrame, (rig.controller.state.value.phase as SessionPhase.Failed).reason)
    }

    @Test
    fun aLargeFrameWhileTheCodeIsStillToBeComparedIsRefusedOnItsHeader() = runTest {
        val rig = pairing(ScriptedMac(alreadyPaired = false))
        rig.controller.connect()
        settle()
        assertEquals(SessionPhase.EnteringPairingCode(attempts = 0), rig.controller.state.value.phase)

        rig.mac.connections.single().deliverBytes(largeFrameHeader)
        settle()

        assertEquals(SessionFailure.MalformedFrame, (rig.controller.state.value.phase as SessionPhase.Failed).reason)
    }
}
