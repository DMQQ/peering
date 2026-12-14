package pl.dmq.peering.feature.stage

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.feature.stage.ReconnectChecklist.Reached
import pl.dmq.peering.feature.stage.ReconnectChecklist.State
import pl.dmq.peering.feature.stage.ReconnectChecklist.Step

class ReconnectChecklistTest {
    @Test
    fun aRedialStartsAtReachingTheMacAfterTheLostLink() {
        val list = ReconnectChecklist(ReconnectStage.Redialling(attempt = 2, overRelay = false))
        assertEquals(listOf(Step.LinkLost, Step.ReachMac(false), Step.Secure, Step.ResumePicture), list.rows.map { it.step })
        assertEquals(listOf(State.DONE, State.CURRENT, State.PENDING, State.PENDING), list.rows.map { it.state })
    }

    @Test
    fun waitingForTheMacHasExactlyOneStepUnderWayAndReachesTheMacNext() {
        val list = ReconnectChecklist(ReconnectStage.WaitingForMac)
        assertEquals(Row(Step.WaitForMac, State.CURRENT), list.rows[1])
        assertEquals(Step.ReachMac(null), list.rows[2].step)
        assertEquals(1, list.rows.count { it.state == State.CURRENT })
        assertEquals(State.DONE, list.rows.first().state)
    }

    @Test
    fun aRedialMovesOnToSecuringAtTheHandshakeAndToThePictureOnceReady() {
        val stage = ReconnectStage.Redialling(attempt = 1, overRelay = null)
        assertEquals(listOf(State.DONE, State.DONE, State.CURRENT, State.PENDING), ReconnectChecklist(stage, Reached.HANDSHAKE).rows.map { it.state })
        assertEquals(listOf(State.DONE, State.DONE, State.DONE, State.CURRENT), ReconnectChecklist(stage, Reached.READY).rows.map { it.state })
    }

    @Test
    fun aStallHasNothingBeforeTheMacAnswersEvenWhenReadyIsReported() {
        val rows = ReconnectChecklist(ReconnectStage.WaitingForMac, Reached.READY).rows
        assertEquals(State.DONE, rows.first().state)
        assertEquals(State.CURRENT, rows.last().state)
    }

    @Test
    fun aRecoveredLinkHasEveryStepDone() {
        assertTrue(ReconnectChecklist(ReconnectStage.WaitingForMac, Reached.RECOVERED).rows.all { it.state == State.DONE })
    }

    private fun Row(step: Step, state: State) = ReconnectChecklist.Row(step, state)
}
