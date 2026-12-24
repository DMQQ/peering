package pl.dmq.peering.wire

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class HostSettingsTest {
    private val full = """{"captureResolution":"half","captureFrameRate":30,"captureCodec":"hevc","screenScale":1,"screenScaleSteps":3,""" +
        """"keepMacAwake":true,"keepAwakeOnBattery":false,"keepAwakeScheduleEnabled":true,"keepAwakeStartHour":9,"keepAwakeEndHour":18,""" +
        """"wakeScheduleHour":7,"keepRunningWithLidClosed":false,"lidCloseRuleInstalled":true,"sleepNow":true}"""

    private fun decode(json: String) = WireJson.decodeFromString(HostSettings.serializer(), json)

    private fun encode(settings: HostSettings) = WireJson.encodeToString(HostSettings.serializer(), settings)

    @Test
    fun everyFieldSurvivesTheRoundTrip() {
        assertTrue(jsonEquals(encode(decode(full)), full))
    }

    @Test
    fun anEmptyPatchIsAnEmptyObject() {
        assertEquals("{}", encode(HostSettings()))
        assertEquals(HostSettings(), decode("{}"))
    }

    @Test
    fun aPatchOverlaysOnlyWhatAPhoneMayShowAtOnce() {
        val state = HostSettings(captureResolution = "full", screenScaleSteps = 3, keepRunningWithLidClosed = false, wakeScheduleHour = 7)

        val merged = state.applying(HostSettings(captureFrameRate = 30, keepMacAwake = true, keepRunningWithLidClosed = true, sleepNow = true))

        assertEquals(state.copy(captureFrameRate = 30, keepMacAwake = true), merged)
    }

    @Test
    fun onlyResolutionRateAndScaleAreStreamPreferences() {
        assertTrue(HostSettings(screenScale = 0).carriesStreamPreferences)
        assertFalse(HostSettings(captureCodec = "h264", keepMacAwake = true).carriesStreamPreferences)
    }

    @Test
    fun theFrameKindIsTheOneTheMacSends() {
        assertArrayEquals(byteArrayOf(0, 0, 0, 3, 0x2F, '{'.code.toByte(), '}'.code.toByte()), FrameEncoder.encode(MessageKind.HostSettings, "{}".toByteArray()))
        assertEquals(MessageKind.HostSettings, MessageKind.fromByte(0x2F))
    }
}
