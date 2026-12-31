package pl.dmq.peering.session.screen

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.agent.MemoryStore
import pl.dmq.peering.wire.HostSettings

class ReportedHostSettingsTest {
    private val store = MemoryStore()

    /** The report behind this: a switch turned on at a connected computer, and shown off again on coming back to the settings. */
    @Test
    fun `what the computer said is still shown after the session ends`() {
        ReportedHostSettings(store).remember("studio", HostSettings(keepMacAwake = true, keepAwakeOnBattery = true, wakeScheduleHour = 7))

        val form = HostSettingsForm(HostSettings(), null, canChange = false, lastReported = ReportedHostSettings(store).of("studio"))

        assertTrue(form.keepsAwake)
        assertTrue(form.keepsAwakeOnBattery)
        assertEquals(7, form.wakeHour)
        assertFalse(form.runsWithLidClosed)
    }

    @Test
    fun `this phone's own choice is shown over what the computer last said`() {
        val form = HostSettingsForm(HostSettings(captureFrameRate = 30), null, canChange = false, lastReported = HostSettings(captureFrameRate = 60, captureCodec = "h264"))

        assertEquals(30, form.frameRate)
        assertEquals("h264", form.codec)
    }

    @Test
    fun `a connected computer has the last word`() {
        val form = HostSettingsForm(HostSettings(), HostSettings(keepMacAwake = false), canChange = true, lastReported = HostSettings(keepMacAwake = true))

        assertFalse(form.keepsAwake)
    }

    @Test
    fun `a lid switch remembered as ready still waits for the computer`() {
        val form = HostSettingsForm(HostSettings(), null, canChange = false, lastReported = HostSettings(lidCloseRuleInstalled = true))

        assertFalse(form.showsLidNote)
        assertFalse(form.lidSwitchEnabled)
        assertFalse(HostSettingsForm(HostSettings(), null, canChange = false, lastReported = HostSettings(screenScaleSteps = 3)).offersScreenSize)
    }

    @Test
    fun `one computer's settings are not shown for another and go with it`() {
        val reported = ReportedHostSettings(store)
        reported.remember("studio", HostSettings(keepMacAwake = true))
        reported.remember("laptop", HostSettings(keepMacAwake = false))

        reported.forget("studio")

        assertNull(reported.of("studio"))
        assertEquals(false, reported.of("laptop")?.keepMacAwake)
    }
}
