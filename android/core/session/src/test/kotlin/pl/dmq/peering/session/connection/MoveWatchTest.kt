package pl.dmq.peering.session.connection

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class MoveWatchTest {
    private fun MoveWatch.unanswered(now: Double, lastReplyAt: Double, restartedAt: Double? = null, evidence: PathEvidence = PathEvidence()) =
        wentUnanswered(restartedAt, lastReplyAt, evidence, now)

    /** Onto the relay at 24.031, onto the forwarded address at 24.551, ended at 25.776 by the relay's 1.2 s: a phone log. */
    @Test
    fun aSecondMoveIsJudgedAsTheDirectPathItLandedOn() {
        val first = MoveWatch().moved(ontoRelay = true, arms = true, lastReplyAt = 21.0, now = 24.031, began = 23.386)
        assertTrue(first.isOnRelay)
        val second = first.moved(ontoRelay = false, arms = true, lastReplyAt = 21.0, now = 24.551)
        assertFalse(second.isOnRelay)
        assertEquals(23.386, second.beganAt)

        val slow = PathEvidence(transportQuietFor = 0.3, roundTrip = 0.42)
        assertFalse(second.unanswered(25.776, 21.0, 24.551, slow))
        assertFalse(second.unanswered(26.5, 21.0, 24.551))
        assertTrue(second.unanswered(26.6, 21.0, 24.551))
        assertFalse("a pong since the first move began answers both", second.unanswered(40.0, 24.2, 24.551))
    }

    @Test
    fun onTheRelayTheWaitIsTheRelaysOwn() {
        val watch = MoveWatch().moved(ontoRelay = true, arms = true, lastReplyAt = 97.0, now = 100.0, began = 98.0)
        assertFalse(watch.unanswered(101.1, 97.0))
        assertTrue(watch.unanswered(101.25, 97.0))
    }

    @Test
    fun aMoveTheComputerNeedNotAnswerStartsNoWaitButRestartsOneAlreadyRunning() {
        val fallBack = MoveWatch().moved(ontoRelay = true, arms = false, lastReplyAt = 99.0, now = 100.0)
        assertFalse(fallBack.unanswered(130.0, 99.0))

        val back = fallBack.moved(ontoRelay = false, arms = true, lastReplyAt = 99.0, now = 200.0)
            .moved(ontoRelay = true, arms = false, lastReplyAt = 99.0, now = 201.5)
        assertTrue(back.isOnRelay)
        assertFalse(back.unanswered(202.6, 99.0))
        assertTrue(back.unanswered(202.75, 99.0))
    }

    @Test
    fun aMoveAfterTheLastOneWasAnsweredBeginsANewRun() {
        val answered = MoveWatch().moved(ontoRelay = true, arms = true, lastReplyAt = 97.0, now = 100.0, began = 98.0)
        assertFalse(answered.isAwaitingReply(lastReplyAt = 100.4))
        val next = answered.moved(ontoRelay = false, arms = true, lastReplyAt = 100.4, now = 110.0)
        assertEquals(110.0, next.beganAt)
        assertTrue(next.isAwaitingReply(lastReplyAt = 100.4))
        assertTrue(next.unanswered(112.0, 100.4))
    }
}
