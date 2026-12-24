package pl.dmq.peering.feature.remote

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class PanelTransitionTest {
    @Test
    fun tappingTheOpenPanelsButtonCloses() {
        assertNull(panelAfterTap(SessionPanel.FILES, SessionPanel.FILES))
    }

    @Test
    fun tappingAnotherButtonSwitchesDirectlyWithoutPassingThroughClosed() {
        assertEquals(SessionPanel.CLIPBOARD, panelAfterTap(SessionPanel.FILES, SessionPanel.CLIPBOARD))
    }

    @Test
    fun tappingWithNothingOpenOpens() {
        assertEquals(SessionPanel.SOURCES, panelAfterTap(null, SessionPanel.SOURCES))
    }

    @Test
    fun theLeavingSurfaceKeepsTheLastPanel() {
        val memory = PanelMemory()
        assertNull(memory.shown(null))
        assertEquals(SessionPanel.SOURCES, memory.shown(SessionPanel.SOURCES))
        assertEquals(SessionPanel.SOURCES, memory.shown(null))
        assertEquals(SessionPanel.FILES, memory.shown(SessionPanel.FILES))
    }
}
