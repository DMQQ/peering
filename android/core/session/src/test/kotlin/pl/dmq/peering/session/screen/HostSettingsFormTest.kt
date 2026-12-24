package pl.dmq.peering.session.screen

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.wire.HostSettings

class HostSettingsFormTest {
    private val chosen = HostSettings(captureFrameRate = 30, captureCodec = "h264", screenScale = 2)

    @Test
    fun theComputerSReportWinsOverThePhoneSStoredChoice() {
        val form = HostSettingsForm(chosen, HostSettings(captureFrameRate = 60, captureCodec = "hevc"), canChange = true)

        assertEquals(60, form.frameRate)
        assertEquals("hevc", form.codec)
    }

    @Test
    fun withoutAReportThePhoneSChoiceShowsThenTheComputerSDefaults() {
        assertEquals(30, HostSettingsForm(chosen, null, canChange = false).frameRate)
        val untouched = HostSettingsForm(HostSettings(), null, canChange = false)

        assertEquals(60, untouched.frameRate)
        assertEquals("hevc", untouched.codec)
        assertEquals(0, untouched.screenScale)
        assertEquals(4, untouched.screenScaleSteps)
        assertEquals(8, untouched.scheduleStartHour)
        assertEquals(20, untouched.scheduleEndHour)
    }

    @Test
    fun screenSizeIsThePhoneSChoiceEvenWhenTheComputerReportsAnother() {
        assertEquals(2, HostSettingsForm(chosen, HostSettings(screenScale = 0), canChange = true).screenScale)
    }

    @Test
    fun theLidSwitchNeedsTheRuleInstalledAtTheComputerUnlessItIsAlreadyOn() {
        fun lid(report: HostSettings, canChange: Boolean = true) = HostSettingsForm(HostSettings(), report, canChange)

        assertFalse(lid(HostSettings()).lidSwitchEnabled)
        assertTrue(lid(HostSettings(lidCloseRuleInstalled = true)).lidSwitchEnabled)
        assertTrue(lid(HostSettings(keepRunningWithLidClosed = true)).lidSwitchEnabled)
        assertFalse(lid(HostSettings(lidCloseRuleInstalled = true), canChange = false).lidSwitchEnabled)
        assertTrue(lid(HostSettings()).showsLidNote)
        assertFalse(lid(HostSettings(lidCloseRuleInstalled = true)).showsLidNote)
    }

    @Test
    fun theSliderIsOfferedOnlyByAConnectedComputerThatHasSteps() {
        fun form(steps: Int?, canChange: Boolean) = HostSettingsForm(HostSettings(), HostSettings(screenScaleSteps = steps), canChange)

        assertTrue(form(3, canChange = true).offersScreenSize)
        assertFalse(form(0, canChange = true).offersScreenSize)
        assertFalse(form(null, canChange = true).offersScreenSize)
        assertFalse(form(3, canChange = false).offersScreenSize)
    }
}
