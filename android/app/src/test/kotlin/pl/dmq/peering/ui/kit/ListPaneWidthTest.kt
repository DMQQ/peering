package pl.dmq.peering.ui.kit

import org.junit.Assert.assertEquals
import org.junit.Test

class ListPaneWidthTest {
    @Test
    fun `a phone on its side keeps the narrow sidebar`() {
        assertEquals(360f, listPaneWidth(windowDp = 915, roomy = false))
    }

    @Test
    fun `a roomy screen grows the sidebar with the window between 360 and 480`() {
        assertEquals(360f, listPaneWidth(windowDp = 840, roomy = true))
        assertEquals(420f, listPaneWidth(windowDp = 1000, roomy = true))
        assertEquals(480f, listPaneWidth(windowDp = 1400, roomy = true))
    }
}
