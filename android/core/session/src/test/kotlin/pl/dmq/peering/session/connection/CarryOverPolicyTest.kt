package pl.dmq.peering.session.connection

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class CarryOverPolicyTest {
    @Test
    fun aMoveOntoTheRelayWithNoReplyFor1Point2SecondsIsGivenUp() {
        assertTrue(CarryOverPolicy.moveWentUnanswered(movedAt = 100.0, restartedAt = 100.0, lastReplyAt = 95.0, now = 101.3))
        assertTrue(CarryOverPolicy.moveWentUnanswered(movedAt = 100.0, restartedAt = null, lastReplyAt = null, now = 102.0))
        assertFalse(CarryOverPolicy.moveWentUnanswered(movedAt = 100.0, restartedAt = 100.0, lastReplyAt = 95.0, now = 101.0))
    }

    @Test
    fun aMoveTheHostAnsweredOrNoMoveAtAllIsLeftAlone() {
        assertFalse(CarryOverPolicy.moveWentUnanswered(movedAt = 100.0, restartedAt = 100.0, lastReplyAt = 101.0, now = 110.0))
        assertFalse(CarryOverPolicy.moveWentUnanswered(movedAt = null, restartedAt = null, lastReplyAt = null, now = 110.0))
    }

    @Test
    fun aKeyframeThroughTheNewPathWithNoPongIsStillAMoveTheHostDidNotFollow() {
        assertTrue(CarryOverPolicy.moveWentUnanswered(movedAt = 100.0, restartedAt = 100.0, lastReplyAt = 95.0, now = 101.3))
    }

    @Test
    fun timeFrozenInTheBackgroundIsNotTheHostsSilenceSoTheWaitRunsFromTheResume() {
        assertFalse(CarryOverPolicy.moveWentUnanswered(movedAt = 100.0, restartedAt = 112.0, lastReplyAt = 95.0, now = 112.5))
        assertFalse(CarryOverPolicy.moveWentUnanswered(movedAt = 100.0, restartedAt = 112.0, lastReplyAt = 95.0, now = 113.0))
        assertTrue(CarryOverPolicy.moveWentUnanswered(movedAt = 100.0, restartedAt = 112.0, lastReplyAt = 95.0, now = 113.3))
    }

    @Test
    fun aSecondMoveBeforeTheAnswerGetsItsOwnWait() {
        assertFalse(CarryOverPolicy.moveWentUnanswered(movedAt = 51.877, restartedAt = 52.914, lastReplyAt = 50.0, now = 53.216))
        assertTrue(CarryOverPolicy.moveWentUnanswered(movedAt = 51.877, restartedAt = 52.914, lastReplyAt = 50.0, now = 54.2))
    }

    @Test
    fun aMoveOffTheRelayThatTheHostNeverAnswersIsGivenUpAfterTwoSeconds() {
        val window = CarryOverPolicy.answerWindowSeconds(ontoDirectPath = true)

        assertEquals(CarryOverPolicy.ANSWER_AFTER_DIRECT_MOVE_SECONDS, window, 0.0)
        assertFalse(CarryOverPolicy.moveWentUnanswered(10.4, null, 10.2, now = 12.3, windowSeconds = window))
        assertTrue(CarryOverPolicy.moveWentUnanswered(10.4, null, 10.2, now = 12.5, windowSeconds = window))
        assertFalse(CarryOverPolicy.moveWentUnanswered(10.4, null, 11.0, now = 30.0, windowSeconds = window))
    }

    @Test
    fun aMoveOntoTheRelayUsesTheShorterWait() {
        assertEquals(CarryOverPolicy.ANSWER_AFTER_MOVE_SECONDS, CarryOverPolicy.answerWindowSeconds(ontoDirectPath = false), 0.0)
    }
}
