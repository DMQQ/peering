package pl.dmq.peering.session.connection

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.connection.CarryOverPolicy.CarryReason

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
        val floor = CarryOverPolicy.ANSWER_AFTER_DIRECT_MOVE_SECONDS

        assertFalse(CarryOverPolicy.moveWentUnanswered(10.4, null, 10.2, now = 12.3, floorSeconds = floor))
        assertTrue(CarryOverPolicy.moveWentUnanswered(10.4, null, 10.2, now = 12.5, floorSeconds = floor))
        assertFalse(CarryOverPolicy.moveWentUnanswered(10.4, null, 11.0, now = 30.0, floorSeconds = floor))
    }

    @Test
    fun theWaitIsThePathsFloorOrTheNextPingAndTwoRoundTripsAndNeverOverFourSeconds() {
        assertEquals(1.2, CarryOverPolicy.answerWindow(1.2, null), 0.0)
        assertEquals(1.2, CarryOverPolicy.answerWindow(1.2, 0.05), 0.0)
        assertEquals(1.8, CarryOverPolicy.answerWindow(1.2, 0.4), 0.001)
        assertEquals(2.0, CarryOverPolicy.answerWindow(2.0, 0.4), 0.0)
        assertEquals(4.0, CarryOverPolicy.answerWindow(2.0, 2.5), 0.0)
    }

    @Test
    fun aPathThatDeliversPacketsButNoReplyIsGivenFourSecondsOneThatDeliversNothingOnlyItsWindow() {
        fun unanswered(now: Double, quietFor: Double) = CarryOverPolicy.moveWentUnanswered(
            100.0, null, 99.0, now, floorSeconds = 2.0, evidence = PathEvidence(transportQuietFor = quietFor, roundTrip = 0.1),
        )
        assertFalse(unanswered(102.5, quietFor = 0.2))
        assertTrue(unanswered(102.5, quietFor = 2.5))
        assertFalse(unanswered(103.9, quietFor = 0.2))
        assertTrue(unanswered(104.0, quietFor = 0.2))
    }

    @Test
    fun aReplySinceTheFirstOfSeveralMovesAnswersThemAll() {
        assertFalse(CarryOverPolicy.moveWentUnanswered(100.5, null, 100.2, now = 130.0, floorSeconds = 2.0, beganAt = 100.0))
        assertTrue(CarryOverPolicy.moveWentUnanswered(100.5, null, 99.9, now = 130.0, floorSeconds = 2.0, beganAt = 100.0))
    }

    @Test
    fun theSilenceAllowedGrowsWithTheRoundTripFromTheLansOneAndAHalfSecondsToFour() {
        assertEquals(1.5, CarryOverPolicy.silenceBeforeCarrying(null), 0.0)
        assertEquals(1.5, CarryOverPolicy.silenceBeforeCarrying(0.005), 0.0)
        assertEquals(1.5, CarryOverPolicy.silenceBeforeCarrying(0.125), 0.0)
        assertEquals(2.68, CarryOverPolicy.silenceBeforeCarrying(0.42), 0.001)
        assertEquals(4.0, CarryOverPolicy.silenceBeforeCarrying(3.5), 0.0)
    }

    @Test
    fun aPathThatDeliversNothingIsGoneAsSoonAsItsSilenceIsUpGraceOrNot() {
        assertEquals(CarryReason.GONE, reason(1.8, quietFor = 1.8, roundTrip = 0.06, settledFor = 19.0))
        assertEquals(CarryReason.GONE, reason(1.6, quietFor = 1.6, roundTrip = 0.01, settledFor = 1.6))
        assertNull(reason(1.4, quietFor = 1.4, roundTrip = 0.01, settledFor = 30.0))
    }

    @Test
    fun aSessionJudgedByItsPongsAloneIsCarriedAfterAMissedPingAndHalfTheNext() {
        assertEquals(CarryReason.GONE, CarryOverPolicy.carryReason(1.6, PathEvidence()))
        assertNull(CarryOverPolicy.carryReason(1.1, PathEvidence()))
    }

    /** Carried 1.5 s after it connected, before its first pong, with a packet arriving about every second: a phone log. */
    @Test
    fun aPathStillDeliveringPacketsIsNotLeftInItsFirstSeconds() {
        assertNull(reason(1.5, quietFor = 1.07, roundTrip = 0.084, settledFor = 1.5))
        assertNull(reason(4.5, quietFor = 0.9, roundTrip = 0.084, settledFor = 4.5))
        assertEquals(CarryReason.SLOW, reason(5.0, quietFor = 0.9, roundTrip = 0.084, settledFor = 5.0))
    }

    /** Pongs 1.7 s late on a path whose answers took 220 ms and whose last packet was a quarter second old: a phone log. */
    @Test
    fun aSlowPathIsKeptUntilTheLongestWaitAnyPathGets() {
        assertNull(reason(1.7, quietFor = 0.26, roundTrip = 0.219, settledFor = 10.0))
        assertNull(reason(3.9, quietFor = 0.26, roundTrip = 0.219, settledFor = 12.0))
        assertEquals(CarryReason.SLOW, reason(4.0, quietFor = 0.26, roundTrip = 0.219, settledFor = 12.0))
    }

    private fun reason(silentFor: Double, quietFor: Double, roundTrip: Double, settledFor: Double) =
        CarryOverPolicy.carryReason(silentFor, PathEvidence(quietFor, roundTrip, settledFor))

    @Test
    fun theAnswerToACheckIsWaitedForAsLongAsThePathNeeds() {
        val waits = listOf(null, 4.0, 200.0, 420.0).map { CarryOverPolicy.answerAfterReturn(roundTripMillis = it) }
        assertEquals(listOf(0.5, 0.5, 1.0, 1.5), waits)
    }
}
