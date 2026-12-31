package pl.dmq.peering.session.path

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.ports.EchoReply
import pl.dmq.peering.session.ports.PathChange

class DirectPathMoverTest {
    private val updates = mutableListOf<PathUpdate>()
    private val sockets = FakePathSockets()

    private fun mover(startsOnRelay: Boolean = true) = DirectPathMover(startsOnRelay, onTailnet = false, onUpdate = updates::add)

    @Test
    fun anAddressToldBeforeTheFirstTurnIsTriedAndMovedOntoWhenItAnswers() {
        val mover = mover()
        mover.announced(listOf("192.168.1.20:51515", "junk"))
        mover.drive(sockets, 0.0)
        assertEquals(listOf("echo 192.168.1.20"), sockets.sent)

        sockets.replies += EchoReply(LAN_MAC, 0.004)
        mover.drive(sockets, 0.1)
        mover.onPathChange(PathChange.VALIDATED, LAN_MAC, sockets)

        assertEquals(listOf("echo 192.168.1.20", "probe 192.168.1.20", "migrate 192.168.1.20"), sockets.sent)
        assertTrue(PathUpdate.OnPath(PathKind.LAN) in updates)
    }

    @Test
    fun aNewRelayRouteQuicheAlreadyValidatedIsMovedOntoWithoutWaitingForAnEvent() {
        sockets.validated += RELAY
        val mover = mover(startsOnRelay = false)
        assertTrue(mover.isMovingToRelay)

        mover.drive(sockets, 0.0)

        assertEquals(listOf("migrate 65.21.127.107"), sockets.sent)
        assertEquals(listOf<PathUpdate>(PathUpdate.OnPath(PathKind.RELAY)), updates)
        assertFalse(mover.isMovingToRelay)
    }

    @Test
    fun aRefusedProbeIsSaidOnce() {
        sockets.refusesProbes = true
        val mover = mover()
        mover.announced(listOf("192.168.1.20:51515"))
        mover.drive(sockets, 0.0)
        for (turn in 1..3) {
            sockets.replies += EchoReply(LAN_MAC, 0.004)
            mover.drive(sockets, turn * 2.0)
        }

        assertEquals(1, updates.count { it is PathUpdate.ProbeRefused })
    }

    @Test
    fun aMoveBackToTheRelayThatQuicheRefusesAsksForANewRoute() {
        val mover = mover()
        mover.announced(listOf("192.168.1.20:51515"))
        mover.drive(sockets, 0.0)
        mover.onPathChange(PathChange.VALIDATED, LAN_MAC, sockets)
        sockets.refusesMoves = true
        sockets.silence = 3.0

        mover.drive(sockets, 3.0)

        assertTrue(PathUpdate.RenewRelay in updates)
    }

    @Test
    fun aNetworkChangeIsActedOnAtTheNextTurn() {
        val mover = mover()
        mover.drive(sockets, 0.0)
        updates.clear()

        mover.networkChanged()
        mover.drive(sockets, 0.1)

        assertEquals(PathUpdate.RenewRelay, updates.first())
    }
}
