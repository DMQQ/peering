package pl.dmq.peering.session.recovery

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test
import pl.dmq.peering.session.recovery.LinkRecoveryIndicator.Stage

class LinkRecoveryIndicatorTest {
    private fun signals(
        ready: Boolean = true,
        stalled: Boolean = false,
        putBack: Boolean = false,
        canMove: Boolean = false,
        attempt: Int = 0,
        overRelay: Boolean? = null,
        answeredAt: Double? = null,
        frames: Long? = null,
    ) = LinkRecoveryIndicator.Signals(ready, stalled, putBack, canMove, attempt, overRelay, answeredAt, frames)

    @Test
    fun aHealthySessionShowsNothing() {
        val indicator = LinkRecoveryIndicator()

        assertNull(indicator.update(signals(answeredAt = 0.0), now = 1.0))
        assertNull(indicator.stage)
    }

    @Test
    fun anAnswerWithNoNewPictureKeepsTheIndicatorUpAndAPictureBringsItDown() {
        val indicator = LinkRecoveryIndicator()
        indicator.update(signals(stalled = true, canMove = true, answeredAt = 0.0, frames = 100), now = 1.0)
        indicator.update(signals(answeredAt = 1.5, frames = 100), now = 2.0)
        indicator.update(signals(answeredAt = 1.5, frames = 100), now = 3.0)
        assertNotNull(indicator.stage)

        indicator.update(signals(answeredAt = 1.5, frames = 101), now = 3.1)
        indicator.update(signals(answeredAt = 1.5, frames = 101), now = 3.8)

        assertNull(indicator.stage)
    }

    @Test
    fun aLinkThatAnswersButSendsNoPictureIsLetGoAfterThePictureWait() {
        val indicator = LinkRecoveryIndicator()
        indicator.update(signals(stalled = true, canMove = true, answeredAt = 0.0, frames = 100), now = 1.0)
        indicator.update(signals(answeredAt = 1.5, frames = 100), now = 2.0)
        indicator.update(signals(answeredAt = 1.5, frames = 100), now = 6.5)

        assertNull(indicator.stage)
    }

    @Test
    fun aQuietLocalSessionThatTheRelayCanTakeSaysItIsMovingThere() {
        val indicator = LinkRecoveryIndicator()
        indicator.update(signals(stalled = true, canMove = true), now = 1.0)

        assertEquals(Stage.MovingToRelay, indicator.stage)
    }

    @Test
    fun theStallClearingOnAPictureWithNoAnswerKeepsTheIndicatorUp() {
        val indicator = LinkRecoveryIndicator()
        indicator.update(signals(stalled = true, canMove = true, answeredAt = 0.0), now = 1.0)
        indicator.update(signals(answeredAt = 0.0), now = 2.4)

        assertEquals(Stage.WaitingForHost, indicator.stage)
    }

    @Test
    fun aStallAFailedMoveAndARedialReadAsOneReconnect() {
        val indicator = LinkRecoveryIndicator()
        indicator.update(signals(stalled = true, canMove = true), now = 1.0)
        indicator.update(signals(), now = 2.4)
        indicator.update(signals(stalled = true), now = 3.0)
        indicator.update(signals(ready = false, putBack = true, attempt = 1, overRelay = true), now = 7.0)
        assertEquals(Stage.Redialling(1, overRelay = true), indicator.stage)

        indicator.update(signals(), now = 8.5)

        assertEquals(Stage.Redialling(1, overRelay = true), indicator.stage)
    }

    @Test
    fun anAnswerAfterTheIndicatorWentUpBringsItDownOnceTheLinkStaysHealthy() {
        val indicator = LinkRecoveryIndicator()
        indicator.update(signals(stalled = true), now = 1.0)

        val recheck = indicator.update(signals(answeredAt = 2.0), now = 2.0)

        assertEquals(2.6, recheck!!, 1e-9)
        assertNotNull(indicator.stage)
        assertNull(indicator.update(signals(answeredAt = 2.0), now = 2.6))
        assertNull(indicator.stage)
    }

    @Test
    fun aStallDuringTheHoldStartsTheWaitAgain() {
        val indicator = LinkRecoveryIndicator()
        indicator.update(signals(stalled = true), now = 1.0)
        indicator.update(signals(answeredAt = 2.0), now = 2.0)
        indicator.update(signals(stalled = true, answeredAt = 2.0), now = 2.3)

        val recheck = indicator.update(signals(answeredAt = 3.0), now = 3.0)

        assertEquals(3.6, recheck!!, 1e-9)
    }

    @Test
    fun aSessionThatEndedForGoodTakesTheIndicatorDownForTheFailureScreen() {
        val indicator = LinkRecoveryIndicator()
        indicator.update(signals(stalled = true), now = 1.0)
        indicator.update(signals(ready = false), now = 2.0)

        assertNull(indicator.stage)
    }
}
