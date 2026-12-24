package pl.dmq.peering.session.screen.panel

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PanelRulesTest {
    private fun due(landscape: Boolean = false, dismissed: Boolean = false, panelOpen: Boolean = false, keyboard: Boolean = false, ready: Boolean = true) =
        TrackpadDue.isDue(landscape, dismissed, panelOpen, keyboard, mosaic = false, immersive = false, ready = ready)

    @Test
    fun `an upright ready screen with nothing up shows the trackpad`() {
        assertTrue(due())
        assertFalse(due(landscape = true))
        assertFalse(due(dismissed = true))
        assertFalse(due(panelOpen = true))
        assertFalse(due(keyboard = true))
        assertFalse(due(ready = false))
    }

    @Test
    fun `a handle pulled far enough or flicked closes the panel`() {
        assertFalse(PanelDrag.closes(40.0, 0.0))
        assertTrue(PanelDrag.closes(61.0, 0.0))
        assertTrue(PanelDrag.closes(20.0, 400.0))
    }

    @Test
    fun `pulling up stretches less and less and never past the limit`() {
        assertEquals(25.0, PanelDrag.offset(25.0), 0.0)
        assertTrue(PanelDrag.offset(-10.0) > -10.0)
        assertTrue(PanelDrag.offset(-10_000.0) > -36.0)
    }
}
