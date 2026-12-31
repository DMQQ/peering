package pl.dmq.peering.feature.remote.caret

import androidx.compose.ui.geometry.Rect
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import pl.dmq.peering.session.screen.viewport.ViewRect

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

    /** At two pixels to a dp: a 400 by 800 canvas, a pill down to 100, a sheet from 450 and the dock from 700. */
    private val area = TypingArea().apply {
        canvas = Rect(0f, 0f, 800f, 1600f)
        status = Rect(100f, 60f, 700f, 200f)
        panel = Rect(0f, 900f, 800f, 1400f)
        dock = Rect(0f, 1400f, 800f, 1540f)
        keyboardBar = Rect(0f, 1000f, 800f, 1100f)
    }

    private fun steering(landscape: Boolean = false, chrome: Boolean = true, panel: Boolean = false, keyboard: Boolean = false) =
        area.steering(density = 2.0, safeTop = 30.0, SteeringCover(landscape, chrome, panel, keyboard))

    @Test
    fun `a steered pointer has the room between the pill and what stands at the foot`() {
        assertEquals(ViewRect(0.0, 100.0, 400.0, 600.0), steering())
        assertEquals(ViewRect(0.0, 100.0, 400.0, 350.0), steering(panel = true))
        assertEquals(ViewRect(0.0, 100.0, 400.0, 400.0), steering(keyboard = true))
    }

    @Test
    fun `chrome that is hidden leaves no edge behind`() = assertEquals(ViewRect(0.0, 30.0, 400.0, 770.0), steering(chrome = false))

    @Test
    fun `sideways only the keyboard bar covers the picture`() {
        assertEquals(ViewRect(0.0, 30.0, 400.0, 770.0), steering(landscape = true, panel = true))
        assertEquals(ViewRect(0.0, 30.0, 400.0, 470.0), steering(landscape = true, keyboard = true))
    }

    @Test
    fun `an open pill that reaches below the sheet leaves nowhere to follow to`() {
        area.status = Rect(100f, 60f, 700f, 1000f)

        assertNull(steering(panel = true))
    }
}
