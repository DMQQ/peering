package pl.dmq.peering.widget

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class DisconnectLinkTest {
    @Test
    fun `a disconnect link round trips and names no computer`() {
        assertEquals("peering://disconnect", WidgetLink.disconnect())
        assertEquals(WidgetLink.Disconnect, WidgetLink.parse(WidgetLink.disconnect()))
        assertNull(WidgetLink.Disconnect.targetHostId)
    }

    @Test
    fun `an unknown command is still rejected`() {
        assertNull(WidgetLink.parse("peering://send"))
        assertNull(WidgetLink.parse("peering://wipe"))
    }

    @Test
    fun endingShellsFromOutsideAsksOnlyWhenShellsAreOpen() {
        val gate = ExternalLinkGate().apply { setLocked(false) }
        val link = WidgetLink.parse(WidgetLink.endShells())

        assertEquals(WidgetLink.EndShells, link)
        assertEquals(WidgetLink.EndShells, gate.submit(WidgetLink.EndShells, hasLiveSession = true, hasLiveShells = false))
        assertEquals(null, gate.submit(WidgetLink.EndShells, hasLiveSession = false, hasLiveShells = true))
        assertEquals(WidgetLink.EndShells, gate.confirm())
    }
}
