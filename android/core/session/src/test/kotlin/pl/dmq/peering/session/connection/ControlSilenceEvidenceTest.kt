package pl.dmq.peering.session.connection

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.connection.ControlSilence.Verdict

/** The timings come from a phone export where sessions still carrying the picture were ended at six seconds. */
class ControlSilenceEvidenceTest {
    private val silence = ControlSilence()

    private fun verdict(lastReplyAt: Double = 94.0, lastPictureAt: Double? = null, moveUnderway: Boolean = false, now: Double = 100.5) =
        silence.judge(true, 0.0, lastReplyAt, null, now - 0.5, lastPictureAt, moveUnderway, now)

    @Test
    fun pongsQuietWithNothingElseArrivingStillEndTheSession() {
        assertEquals(Verdict.Expired, verdict())
    }

    @Test
    fun aPictureArrivingKeepsTheSessionThoughNoPongHasCome() {
        assertEquals(Verdict.Healthy, verdict(lastPictureAt = 100.0))
    }

    @Test
    fun aPictureFromBeforeTheSilenceKeepsNothing() {
        assertEquals(Verdict.Expired, verdict(lastPictureAt = 96.0))
    }

    @Test
    fun aMoveBackToTheRelayIsWaitedFor() {
        assertEquals(Verdict.Healthy, verdict(moveUnderway = true))
    }

    @Test
    fun picturesWithNoPongForEightSecondsIsAStuckControlChannel() {
        assertEquals(Verdict.Healthy, verdict(lastReplyAt = 93.0, lastPictureAt = 100.4))
        assertEquals(Verdict.Expired, verdict(lastReplyAt = 92.0, lastPictureAt = 100.4))
    }

    @Test
    fun aMovingPictureHidesAShortPongDelayButNotALongOne() {
        assertFalse(ControlSilence.showsStall(routeAnswering = true, quietFor = 2.0))
        assertTrue(ControlSilence.showsStall(routeAnswering = true, quietFor = 3.5))
        assertTrue(ControlSilence.showsStall(routeAnswering = false, quietFor = 2.0))
    }

    @Test
    fun aMoveIsStillWaitedForPastThePictureLimit() {
        assertEquals(Verdict.Healthy, verdict(lastReplyAt = 85.0, moveUnderway = true))
    }

    @Test
    fun pastTheCeilingNeitherPicturesNorAMoveKeepTheSession() {
        assertEquals(Verdict.Expired, verdict(lastReplyAt = 79.0, lastPictureAt = 100.0, moveUnderway = true))
    }
}
