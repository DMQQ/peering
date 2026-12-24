package pl.dmq.peering.session.screen.layout

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class SessionStatsReadoutTest {
    @Test
    fun `nothing asked for shows nothing`() {
        assertNull(SessionStatsReadout.line(false, false, 40.0, 30.0, 2000.0))
    }

    @Test
    fun `ping alone is rounded and absent before it is measured`() {
        assertEquals("42 ms", SessionStatsReadout.line(true, false, 41.6, 0.0, 0.0))
        assertNull(SessionStatsReadout.line(true, false, null, 0.0, 0.0))
    }

    @Test
    fun `video figures use kilobits below a megabit`() {
        assertEquals("30 fps · 640 kbps", SessionStatsReadout.line(false, true, null, 29.7, 640.0))
        assertEquals("60 fps · 2.5 Mbps", SessionStatsReadout.line(false, true, null, 60.0, 2460.0))
    }

    @Test
    fun `all of it has ping first`() {
        assertEquals("63 ms · 30 fps · 1.2 Mbps", SessionStatsReadout.line(true, true, 63.0, 30.0, 1200.0))
    }
}
