package pl.dmq.peering.session.controller

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.testing.FakeClock

class PictureWatchTest {
    private val clock = FakeClock()
    private val watch = PictureWatch(clock, lane = null)
        .also { it.takeEscalation(isDescribed = true) }

    @Test
    fun aPictureStillWaitingAfterTheStallTimeIsNudgedOncePerInterval() {
        assertEquals(PictureEscalation.NONE, watch.takeEscalation(isDescribed = true))
        clock.advance(6.0)
        assertEquals(PictureEscalation.KEYFRAME, watch.takeEscalation(isDescribed = true))
        assertEquals(PictureEscalation.NONE, watch.takeEscalation(isDescribed = true))
        clock.advance(6.0)
        assertEquals(PictureEscalation.KEYFRAME, watch.takeEscalation(isDescribed = true))
    }

    @Test
    fun afterThreeNudgesItWaitsThenReopensThePictureOnce() {
        repeat(3) {
            clock.advance(6.0)
            assertEquals(PictureEscalation.KEYFRAME, watch.takeEscalation(isDescribed = true))
        }
        clock.advance(6.0)
        assertEquals(PictureEscalation.NONE, watch.takeEscalation(isDescribed = true))
        clock.advance(6.0)
        assertEquals(PictureEscalation.REOPEN, watch.takeEscalation(isDescribed = true))
    }

    @Test
    fun aPictureThatStillDoesNotComeAfterTheReopenReplacesTheConnection() {
        clock.advance(30.0)
        assertEquals(PictureEscalation.REOPEN, watch.takeEscalation(isDescribed = true))
        watch.restart(automatic = true)
        clock.advance(30.0)
        assertEquals(PictureEscalation.RECONNECT, watch.takeEscalation(isDescribed = true))
    }

    @Test
    fun aPersonAskingToRetryStartsTheEscalationOver() {
        clock.advance(30.0)
        watch.restart(automatic = true)
        watch.restart()
        clock.advance(30.0)
        assertEquals(PictureEscalation.REOPEN, watch.takeEscalation(isDescribed = true))
    }

    @Test
    fun aWatchKnowsWhetherAPictureHasArrivedAndForgetsItOnRestart() {
        assertFalse(watch.hasSeenPicture)
        watch.noteSeen()
        assertTrue(watch.hasSeenPicture)
        watch.restart()
        assertFalse(watch.hasSeenPicture)
    }

    @Test
    fun aPictureThatArrivedIsNeverEscalated() {
        watch.noteSeen()
        clock.advance(120.0)
        assertEquals(PictureEscalation.NONE, watch.takeEscalation(isDescribed = true))
    }

    @Test
    fun aPicturePausedOnPurposeIsNeverEscalated() {
        watch.notePaused(true)
        clock.advance(120.0)
        assertEquals(PictureEscalation.NONE, watch.takeEscalation(isDescribed = true))
    }

    @Test
    fun resumingAPausedPictureStartsTheWaitOver() {
        watch.notePaused(true)
        clock.advance(120.0)
        watch.notePaused(false)
        assertEquals(PictureEscalation.NONE, watch.takeEscalation(isDescribed = true))
        clock.advance(6.0)
        assertEquals(PictureEscalation.KEYFRAME, watch.takeEscalation(isDescribed = true))
    }

    @Test
    fun aStreamTheComputerHasNotDescribedYetIsNotEscalatedAndTheWaitBeginsWithTheDescription() {
        clock.advance(40.0)
        assertEquals(PictureEscalation.NONE, watch.takeEscalation(isDescribed = false))
        assertEquals(PictureEscalation.NONE, watch.takeEscalation(isDescribed = true))
        clock.advance(6.0)
        assertEquals(PictureEscalation.KEYFRAME, watch.takeEscalation(isDescribed = true))
    }
}
