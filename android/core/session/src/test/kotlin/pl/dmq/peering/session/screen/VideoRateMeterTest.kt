package pl.dmq.peering.session.screen

import org.junit.Assert.assertEquals
import org.junit.Test

class VideoRateMeterTest {
    private val meter = VideoRateMeter()

    @Test
    fun theFirstReadingSaysNothingYet() {
        assertEquals(VideoRate(), meter.sample(VideoCounters(100, 1_000), 1.0))
    }

    @Test
    fun ratesComeFromTheDifferenceAndSettleTowardsNewOnes() {
        meter.sample(VideoCounters(0, 0), 0.0)

        assertEquals(VideoRate(60.0, 800.0), meter.sample(VideoCounters(60, 100_000), 1.0))
        val next = meter.sample(VideoCounters(90, 150_000), 2.0)

        assertEquals(48.0, next.framesPerSecond, 1e-9)
        assertEquals(640.0, next.kilobitsPerSecond, 1e-9)
    }

    @Test
    fun countersThatRestartedAreNotANegativeRate() {
        meter.sample(VideoCounters(0, 0), 0.0)
        meter.sample(VideoCounters(60, 100_000), 1.0)

        assertEquals(VideoRate(), meter.sample(VideoCounters(1, 10), 2.0))
    }
}
