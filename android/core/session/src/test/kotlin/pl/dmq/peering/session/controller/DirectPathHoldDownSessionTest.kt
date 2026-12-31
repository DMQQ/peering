@file:OptIn(ExperimentalCoroutinesApi::class)

package pl.dmq.peering.session.controller

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.path.PathKind
import pl.dmq.peering.session.ports.PathInUse
import pl.dmq.peering.session.ports.PathReading
import pl.dmq.peering.session.ports.PeerAddress

/** A relayed session kept where it is until another path has earned the move, on one connection to the scripted Mac. */
class DirectPathHoldDownSessionTest {
    private val forward = PeerAddress("203.0.113.7", 51515)
    private val probeOfLan = "probe ${macLan.host}"

    /** A turn every quarter second from [from] for [seconds], each answering what [address] was last asked. */
    private fun ScriptedPaths.keepAnswering(address: PeerAddress, from: Double, seconds: Double) {
        for (step in 0..(seconds * 4).toInt()) {
            val now = from + step * 0.25
            if (done.removeAll { it == "echo ${address.host}" }) answers(address, now) else turn(now)
        }
    }

    private fun ScriptedPaths.probes() = done.filter { it.startsWith("probe") }

    @Test
    fun aSessionStaysOnTheRelayWhenTheDirectPathAnswersClearlySlower() = runTest {
        val rig = relayRig()
        connect(rig)
        announce(rig, macLan)
        val paths = rig.paths
        paths.pathInUse = PathInUse(checkNotNull(paths.relay), roundTripSeconds = 0.1)

        for (step in 0..8) {
            paths.turn(step * 0.25)
            paths.answers(macLan, step * 0.25 + 0.02, roundTrip = 0.3)
        }
        publish()

        assertFalse(probeOfLan in paths.done)
        assertNull(rig.controller.state.value.movedPath)
    }

    @Test
    fun aSessionWhosePathWentSilentLeavesTheRelayOnlyForAPathThatKeepsAnswering() = runTest {
        val rig = relayRig()
        connect(rig)
        val paths = moveToLan(rig)
        announce(rig, macLan, forward)
        paths.silence = 2.0
        paths.turn(20.0)
        paths.silence = 0.0

        paths.answers(macLan, 20.1)
        paths.keepAnswering(forward, from = 20.25, seconds = 2.75)
        assertEquals("only the first move onto the LAN", listOf(probeOfLan), paths.probes())
        publish()
        assertEquals(PathKind.RELAY, rig.controller.state.value.movedPath)

        paths.keepAnswering(forward, from = 23.25, seconds = 2.5)
        assertEquals(listOf(probeOfLan, "probe ${forward.host}"), paths.probes())
        paths.validates(forward)
        publish()

        assertEquals(PathKind.FORWARD, rig.controller.state.value.movedPath)
        assertEquals(1, rig.mac.connections.size)
    }

    @Test
    fun aNewRelayRouteDoesNotWipeTheRestOfThePathThatWentSilent() = runTest {
        val rig = relayRig()
        connect(rig)
        val paths = moveToLan(rig)
        paths.silence = 2.0
        paths.turn(3.0)
        paths.silence = 0.0
        rig.grantRoute(token = 9)
        rig.controller.networkChanged()
        paths.turn(3.5)
        settle()
        paths.turn(3.75)
        paths.validates(checkNotNull(paths.relay))
        settle()
        paths.done.clear()

        paths.keepAnswering(macLan, from = 4.0, seconds = 4.0)

        assertFalse(probeOfLan in paths.done)
        paths.keepAnswering(macLan, from = 8.25, seconds = 5.0)
        assertTrue("its rest over and every question answered", probeOfLan in paths.done)
    }

    @Test
    fun aMoveIsNotGivenUpWhileTheNewPathStillDeliversPackets() = runTest {
        val rig = relayRig()
        connect(rig)
        val connection = rig.mac.connections.single()
        connection.pathReading = PathReading(quietForSeconds = 0.2, roundTripSeconds = 0.1)
        rig.mac.answersPings = false

        moveToLan(rig)
        advanceTimeBy(2_600)
        runCurrent()
        assertFalse("ended while its transport delivered packets", connection.closed)

        rig.mac.answersPings = true
        advanceTimeBy(5_000)
        runCurrent()
        assertFalse(connection.closed)
    }
}
