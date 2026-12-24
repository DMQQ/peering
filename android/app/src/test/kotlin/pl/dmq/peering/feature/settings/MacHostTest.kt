package pl.dmq.peering.feature.settings

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.wire.HostSettings

class MacHostTest {
    private fun host(live: HostSettings?, choices: HostSettings = HostSettings()) = MacHost(live, choices, change = { error("not asked") })

    @Test
    fun theComputersValueWinsOverThePhonesChoiceAndTheDefault() {
        assertEquals(60, host(null).frameRate)
        assertEquals(30, host(null, HostSettings(captureFrameRate = 30)).frameRate)
        assertEquals("h264", host(HostSettings(captureCodec = "h264"), HostSettings(captureCodec = "hevc")).codec)
    }

    @Test
    fun lidCloseCanOnlyBeSwitchedOnOnceTheComputerAllowsIt() {
        assertFalse(host(HostSettings()).canToggleLidClosed)
        assertTrue(host(HostSettings(lidCloseRuleInstalled = true)).canToggleLidClosed)
        assertTrue(host(HostSettings(keepRunningWithLidClosed = true)).canToggleLidClosed)
    }
}
