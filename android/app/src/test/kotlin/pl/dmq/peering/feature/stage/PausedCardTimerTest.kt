package pl.dmq.peering.feature.stage

import org.junit.Assert.assertEquals
import org.junit.Test

class PausedCardTimerTest {
    @Test
    fun aMissingPictureIsToldAfterFourSeconds() {
        assertEquals(4_000L, PausedCardTimer.delayMs(sessionReady = true, hasPicture = false, reconnecting = false))
    }

    @Test
    fun nothingIsToldWhileThereIsAPictureOrNoSessionOrAReconnectCard() {
        assertEquals(null, PausedCardTimer.delayMs(sessionReady = true, hasPicture = true, reconnecting = false))
        assertEquals(null, PausedCardTimer.delayMs(sessionReady = false, hasPicture = false, reconnecting = false))
        assertEquals(null, PausedCardTimer.delayMs(sessionReady = true, hasPicture = false, reconnecting = true))
    }
}
