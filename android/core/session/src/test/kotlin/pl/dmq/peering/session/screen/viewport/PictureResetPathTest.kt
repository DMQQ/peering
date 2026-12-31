package pl.dmq.peering.session.screen.viewport

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** The way back to the fit is one move: the picture never rises past where it is going to come down again. */
class PictureResetPathTest {
    private class Cover(val name: String, val top: Double?, val gap: Double?)

    private val canvas = ViewSize(393.0, 852.0)

    @Test
    fun `with nothing open the picture goes straight to its rest`() = goesStraight(Cover("nothing open", null, null))

    @Test
    fun `under the trackpad the picture goes straight to its rest`() = goesStraight(Cover("the trackpad open", 480.0, 8.0))

    @Test
    fun `under the keyboard bar the picture goes straight to its rest`() = goesStraight(Cover("the keyboard bar up", 460.0, null))

    private fun goesStraight(cover: Cover) {
        for (zoom in listOf(2.0, 4.0, 6.0)) for (down in listOf(-200.0, 0.0, 200.0)) goesStraight(cover, zoom, down)
    }

    private fun goesStraight(cover: Cover, zoom: Double, down: Double) {
        val case = "${cover.name} ${zoom}x panned $down"
        val machine = PictureViewportMachine(
            ViewportScene(canvas, ViewSize(2880.0, 1800.0), topInset = 59.0, coverTop = cover.top, restingGap = cover.gap),
        )
        machine.pinch(zoom, ViewPoint(canvas.width / 2, canvas.height / 2))
        machine.endPinch()
        machine.pan(ViewSize(60.0, down))
        repeat(240) { machine.tick(1.0 / 120) }

        val start = machine.drawn.pan.height
        val rest = machine.fittedRest.pan.height
        machine.reset()
        assertEquals("$case jumped as the button was pressed", start, machine.drawn.pan.height, 0.01)
        val path = List(240) {
            machine.tick(1.0 / 120)
            machine.drawn.pan.height
        }

        assertEquals(case, machine.fittedRest, machine.drawn)
        val low = minOf(start, rest) - 1
        val high = maxOf(start, rest) + 1
        assertTrue("$case left the way from $start to $rest: ${path.min()} to ${path.max()}", path.all { it in low..high })
    }
}
