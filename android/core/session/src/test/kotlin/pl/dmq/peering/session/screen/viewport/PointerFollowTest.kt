package pl.dmq.peering.session.screen.viewport

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.wire.NormalizedPoint

/** A 1600 by 1000 picture on a 400 by 800 canvas: fitted it is 400 by 250, drawn from 275 to 525. */
class PointerFollowTest {
    private val canvas = ViewSize(400.0, 800.0)
    private val pixels = ViewSize(1600.0, 1000.0)
    private val whole = ViewRect(0.0, 0.0, 400.0, 800.0)

    private fun travel(x: Double, y: Double, zoom: Double, pan: ViewSize = ViewSize.ZERO, visible: ViewRect = whole): ViewSize =
        PointerFollow(canvas, pixels, 1.0, visible).travel(NormalizedPoint(x, y), PictureViewport(zoom, pan))

    @Test
    fun `a fitted picture never moves`() = assertEquals(ViewSize(0.0, 0.0), travel(0.99, 0.99, zoom = 1.0))

    @Test
    fun `the picture stays still while the pointer is away from the edges`() = assertEquals(ViewSize(0.0, 0.0), travel(0.55, 0.5, zoom = 3.0))

    @Test
    fun `a pointer nearing an edge is brought back to the margin`() {
        val moved = travel(0.66, 0.5, zoom = 3.0)

        assertTrue(moved.width < 0)
        val drawn = CanvasGeometry.point(NormalizedPoint(0.66, 0.5), canvas, pixels, PictureViewport(3.0, moved))
        assertEquals(340.0, drawn!!.x, 0.01)
        assertEquals(0.0, moved.height, 0.0001)
    }

    @Test
    fun `the picture's own edge is never pulled inside the screen`() {
        // Three times 400 wide leaves 400 hidden on each side.
        assertEquals(-400.0, travel(1.0, 0.5, zoom = 3.0).width, 0.0001)
        assertEquals(400.0, travel(0.0, 0.5, zoom = 3.0).width, 0.0001)
    }

    @Test
    fun `a picture panned past its edge is not pushed back the other way`() =
        assertEquals(0.0, travel(1.0, 0.5, zoom = 3.0, pan = ViewSize(-460.0, 0.0)).width, 0.0001)

    @Test
    fun `what covers the bottom of the screen counts as an edge`() {
        // 250 tall at three times is 750: shorter than the screen, taller than what a panel leaves.
        assertEquals(-275.0, travel(0.5, 1.0, zoom = 3.0, visible = ViewRect(0.0, 0.0, 400.0, 500.0)).height, 0.0001)
    }

    @Test
    fun `a picture shorter than the screen still follows the pointer to the part of it left off the top or the bottom`() {
        // 250 tall at twice is 500, drawn from 150 to 650 at rest: moved 200 up or down, 50 of it is off the screen.
        assertEquals(50.0, travel(0.5, 0.0, zoom = 2.0, pan = ViewSize(0.0, -200.0)).height, 0.0001)
        assertEquals(-50.0, travel(0.5, 1.0, zoom = 2.0, pan = ViewSize(0.0, 200.0)).height, 0.0001)
    }

    @Test
    fun `a zoomed picture dragged partly off the top comes back down under a pointer steered up to it`() {
        val machine = PictureViewportMachine(ViewportScene(canvas, pixels, 1.0, 0.0, null, null, ViewSize.ZERO))
        machine.pinch(2.0, ViewPoint(200.0, 400.0))
        machine.endPinch()
        machine.pan(ViewSize(0.0, -200.0))
        assertEquals(-200.0, machine.drawn.pan.height, 0.0001)

        machine.pan(PointerFollow(canvas, pixels, 1.0, whole).travel(NormalizedPoint(0.5, 0.0), machine.drawn))

        assertEquals(-150.0, machine.drawn.pan.height, 0.0001)
    }

    @Test
    fun `a picture shorter than the screen and wholly on it stays where it is`() {
        assertEquals(0.0, travel(0.5, 0.0, zoom = 2.0, pan = ViewSize(0.0, -40.0)).height, 0.0001)
        assertEquals(0.0, travel(0.5, 1.0, zoom = 2.0, pan = ViewSize(0.0, 40.0)).height, 0.0001)
    }
}
