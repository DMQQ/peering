package pl.dmq.peering.session.video

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.session.video.VideoConfigWatch.Step

class VideoConfigWatchTest {
    private fun VideoConfigWatch.at(now: Double, readyAt: Double? = 10.0, hasConfig: Boolean = false, applies: Boolean = true) =
        advance(now, readyAt, hasConfig, applies)

    @Test
    fun nothingIsAskedBeforeTheWaitHasPassed() {
        assertEquals(Step.Wait, VideoConfigWatch().at(10 + VideoConfigWatch.WAIT_BEFORE_ASKING_SECONDS - 0.1))
    }

    @Test
    fun aSessionWithNoDescriptionAfterTheWaitAsksThenWaitsAgainBeforeTheNextAsk() {
        val watch = VideoConfigWatch()
        val first = 10 + VideoConfigWatch.WAIT_BEFORE_ASKING_SECONDS

        assertEquals(Step.Ask, watch.at(first))
        assertEquals(Step.Wait, watch.at(first + 0.5))
        assertEquals(Step.Ask, watch.at(first + VideoConfigWatch.WAIT_BEFORE_ASKING_SECONDS))
    }

    @Test
    fun itStopsAfterTheAllowedAsks() {
        val watch = VideoConfigWatch()
        val asked = (0 until 40).count { watch.at(10 + it * 0.5) == Step.Ask }

        assertEquals(VideoConfigWatch.ASKS_ALLOWED, asked)
    }

    @Test
    fun aDescribedStreamAPausedPictureOrAnUnreadySessionNeverAsks() {
        val watch = VideoConfigWatch()

        assertEquals(Step.Wait, watch.at(100.0, hasConfig = true))
        assertEquals(Step.Wait, watch.at(100.0, applies = false))
        assertEquals(Step.Wait, watch.at(100.0, readyAt = null))
    }

    @Test
    fun unansweredAsksEndInOneRedial() {
        val watch = VideoConfigWatch()
        val steps = (0 until 60).map { watch.at(10 + it * 0.5) }.filter { it != Step.Wait }

        assertEquals(listOf(Step.Ask, Step.Ask, Step.Redial), steps)
    }

    @Test
    fun aDescriptionBeforeTheRedialCancelsIt() {
        val watch = VideoConfigWatch()
        watch.at(13.0)
        watch.at(16.0)
        watch.at(17.0, hasConfig = true)

        assertEquals(Step.Wait, watch.at(40.0, readyAt = null))
        assertEquals(Step.Ask, watch.at(40.0))
    }

    @Test
    fun aDescriptionThatArrivesStartsTheCountOverForTheNextStream() {
        val watch = VideoConfigWatch()
        repeat(40) { watch.at(10 + it * 0.5) }
        watch.at(40.0, hasConfig = true)

        assertEquals(Step.Ask, watch.at(100.0))
    }
}
