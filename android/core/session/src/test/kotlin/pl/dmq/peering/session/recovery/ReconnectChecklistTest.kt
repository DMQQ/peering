package pl.dmq.peering.session.recovery

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.recovery.LinkRecoveryIndicator.Stage
import pl.dmq.peering.session.recovery.ReconnectChecklist.Reached
import pl.dmq.peering.session.recovery.ReconnectChecklist.Row
import pl.dmq.peering.session.recovery.ReconnectChecklist.State
import pl.dmq.peering.session.recovery.ReconnectChecklist.Step

class ReconnectChecklistTest {
    @Test
    fun aRedialStartsAtReachingTheHostAfterTheLostLink() {
        val list = ReconnectChecklist(Stage.Redialling(attempt = 2, overRelay = false))

        assertEquals(listOf(Step.LinkLost, Step.ReachHost(false), Step.Secure, Step.ResumePicture), list.rows.map { it.step })
        assertEquals(listOf(State.Done, State.Current, State.Pending, State.Pending), list.rows.map { it.state })
    }

    @Test
    fun aMoveOntoTheRelayIsFollowedByReachingTheHostOverIt() {
        val list = ReconnectChecklist(Stage.MovingToRelay)

        assertEquals(
            listOf(Step.LinkLost, Step.MoveToRelay, Step.ReachHost(true), Step.Secure, Step.ResumePicture),
            list.rows.map { it.step },
        )
        assertEquals(1, list.rows.count { it.state == State.Current })
    }

    @Test
    fun waitingForTheHostHasExactlyOneStepUnderWay() {
        val list = ReconnectChecklist(Stage.WaitingForHost)

        assertEquals(Row(Step.WaitForHost, State.Current), list.rows[1])
        assertEquals(State.Done, list.rows.first().state)
    }

    @Test
    fun aRedialMovesOnToSecuringAtTheHandshakeAndToThePictureOnceReady() {
        val handshake = ReconnectChecklist(Stage.Redialling(1, null), Reached.Handshake)
        val ready = ReconnectChecklist(Stage.Redialling(1, null), Reached.Ready)

        assertEquals(listOf(State.Done, State.Done, State.Current, State.Pending), handshake.rows.map { it.state })
        assertEquals(listOf(State.Done, State.Done, State.Done, State.Current), ready.rows.map { it.state })
    }

    @Test
    fun aRecoveredLinkHasEveryStepDone() {
        val list = ReconnectChecklist(Stage.WaitingForHost, Reached.Recovered)

        assertTrue(list.rows.all { it.state == State.Done })
    }
}
