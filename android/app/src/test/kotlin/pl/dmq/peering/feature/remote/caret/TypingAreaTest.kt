package pl.dmq.peering.feature.remote.caret

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class TypingAreaTest {
    @Test
    fun `the visible part runs from under the status pill to the top of the keyboard bar`() {
        val visible = visibleCanvas(393.0, 800.0, statusBottom = 100.0, barTop = 500.0, gap = 8.0)!!

        assertEquals(108.0, visible.top, 0.0)
        assertEquals(392.0, visible.height, 0.0)
        assertEquals(393.0, visible.width, 0.0)
    }

    @Test
    fun `without a status pill the picture is visible from the top`() {
        val visible = visibleCanvas(393.0, 800.0, statusBottom = null, barTop = 500.0, gap = 8.0)!!

        assertEquals(0.0, visible.top, 0.0)
    }

    @Test
    fun `a bar below the canvas is cut at the canvas`() {
        val visible = visibleCanvas(393.0, 800.0, statusBottom = null, barTop = 900.0, gap = 8.0)!!

        assertEquals(800.0, visible.height, 0.0)
    }

    @Test
    fun `nothing is visible when the pill reaches the bar`() {
        assertNull(visibleCanvas(393.0, 800.0, statusBottom = 500.0, barTop = 500.0, gap = 8.0))
    }
}
