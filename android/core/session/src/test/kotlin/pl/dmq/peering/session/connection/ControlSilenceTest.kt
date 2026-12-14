package pl.dmq.peering.session.connection

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.connection.ControlSilence.Verdict

class ControlSilenceTest {
    private val silence = ControlSilence(limitSeconds = 10.0)

    /** A watchdog that ticked half a second ago, which is how it normally runs. */
    private fun verdict(
        isReady: Boolean = true,
        readyAt: Double? = 0.0,
        lastReplyAt: Double? = null,
        restartedAt: Double? = null,
        previousCheckAt: Double? = 99.5,
        now: Double = 100.0,
    ) = silence.judge(isReady, readyAt, lastReplyAt, restartedAt, previousCheckAt, now = now)

    @Test
    fun aLinkQuietForMoreThanTheStallLimitIsStale() {
        assertTrue(silence.isStalled(true, 0.0, 98.0, null, 100.0))
        assertFalse(silence.isStalled(true, 0.0, 99.0, null, 100.0))
    }

    @Test
    fun aSessionStillWaitingForItsFirstAnswerIsNotCalledStaleInTheFirstSeconds() {
        val silence = ControlSilence()

        assertFalse(silence.isStalled(true, 0.0, null, null, 3.0))
        assertTrue(silence.isStalled(true, 0.0, null, null, 5.0))
    }

    @Test
    fun aLinkThatIsNotReadyIsNeverStale() {
        assertFalse(silence.isStalled(false, 0.0, 1.0, null, 100.0))
    }

    @Test
    fun aFreezeEndingRestartsTheStallClock() {
        assertFalse(silence.isStalled(true, 0.0, 10.0, 99.5, 100.0))
    }

    @Test
    fun aChannelThatHasAnsweredRecentlyIsHealthy() {
        assertEquals(Verdict.Healthy, verdict(lastReplyAt = 97.0))
    }

    @Test
    fun aChannelSilentPastTheLimitHasExpired() {
        assertEquals(Verdict.Expired, verdict(lastReplyAt = 89.0))
    }

    @Test
    fun beforeTheFirstReplyTheClockRunsFromWhenTheSessionBecameReady() {
        assertEquals(Verdict.Healthy, verdict(readyAt = 95.0))
        assertEquals(Verdict.Expired, verdict(readyAt = 80.0))
    }

    @Test
    fun aSessionThatIsNotReadyNeverExpires() {
        assertEquals(Verdict.Healthy, verdict(isReady = false, readyAt = 0.0, lastReplyAt = 0.0))
    }

    @Test
    fun withNoBaselineThereIsNoOpinion() {
        assertEquals(Verdict.Healthy, verdict(readyAt = null, lastReplyAt = null))
    }

    @Test
    fun theLimitItselfIsNotYetExpired() {
        assertEquals(Verdict.Healthy, verdict(lastReplyAt = 90.0))
    }

    @Test
    fun aWatchdogThatWasFrozenDoesNotBlameTheNetwork() {
        assertEquals(Verdict.ResumedFromFreeze, verdict(lastReplyAt = 70.0, previousCheckAt = 75.0))
    }

    @Test
    fun aFreezeThatLeftTheChannelRecentlyAnsweredIsNotAnIssue() {
        assertEquals(Verdict.Healthy, verdict(lastReplyAt = 98.0, previousCheckAt = 75.0))
    }

    @Test
    fun afterAFreezeTheClockRunsFromWhenItEnded() {
        assertEquals(Verdict.Healthy, verdict(lastReplyAt = 70.0, restartedAt = 95.0))
        assertEquals(Verdict.Expired, verdict(lastReplyAt = 70.0, restartedAt = 85.0))
    }

    @Test
    fun aFirstCheckHasNoPreviousTickToCompareWith() {
        assertEquals(Verdict.Expired, verdict(lastReplyAt = 70.0, previousCheckAt = null))
    }

    @Test
    fun aGapJustUnderTheFreezeThresholdStillCountsAsSilence() {
        assertEquals(Verdict.Expired, verdict(lastReplyAt = 70.0, previousCheckAt = 97.5))
    }
}
