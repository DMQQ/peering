package pl.dmq.peering.session.controller

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.connection.LivenessMonitor
import pl.dmq.peering.session.ports.Clock

class SilencePolicyTest {
    @Test
    fun theForegroundLimitIsTheControlSilenceDefault() {
        assertEquals(6.0, SilencePolicy.limitSeconds(backgrounded = false), 0.0)
    }

    @Test
    fun aBackgroundedAppIsGivenMoreRoom() {
        assertTrue(SilencePolicy.limitSeconds(backgrounded = true) > SilencePolicy.limitSeconds(backgrounded = false))
    }

    @Test
    fun theSilenceCountedFromReturnIsJudgedByTheSixSecondLimit() {
        val liveness = LivenessMonitor(object : Clock {
            override fun monotonicSeconds() = 0.0
            override fun unixSeconds() = 0L
        })
        liveness.resetSilence()

        assertFalse(liveness.isSilent(nowSeconds = 6.0, limitSeconds = SilencePolicy.limitSeconds(backgrounded = false)))
        assertTrue(liveness.isSilent(nowSeconds = 6.1, limitSeconds = SilencePolicy.limitSeconds(backgrounded = false)))
    }
}
