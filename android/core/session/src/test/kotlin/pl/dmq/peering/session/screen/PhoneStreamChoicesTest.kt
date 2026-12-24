package pl.dmq.peering.session.screen

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.wire.HostSettings

class PhoneStreamChoicesTest {
    private val choices = PhoneStreamChoices.unstored()

    @Test
    fun withNothingChosenOnlyFullCaptureIsAsked() {
        assertEquals(HostSettings(captureResolution = "full"), choices.patch)
    }

    @Test
    fun onlyRateScaleAndCodecAreRemembered() {
        choices.remember(HostSettings(captureResolution = "half", captureFrameRate = 30, captureCodec = "h264", screenScale = 2, keepMacAwake = true))

        assertEquals(HostSettings(captureResolution = "full", captureFrameRate = 30, captureCodec = "h264", screenScale = 2), choices.patch)
    }

    @Test
    fun aLaterPatchWithoutAFieldKeepsTheEarlierChoice() {
        choices.remember(HostSettings(captureFrameRate = 30))
        choices.remember(HostSettings(screenScale = 0))

        assertEquals(HostSettings(captureResolution = "full", captureFrameRate = 30, screenScale = 0), choices.patch)
    }
}
