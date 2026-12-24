package pl.dmq.peering.session.screen.viewport

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class CanvasViewportTest {
    private val canvas = ViewSize(852.0, 393.0)
    private val fitted = ViewSize(698.0, 393.0)

    private fun limit(zoom: Double, margin: ViewSize = ViewSize.ZERO) =
        CanvasViewport.panLimit(canvas, fitted, zoom, margin)

    private fun margin(chrome: List<ViewRect>, gap: Double) = CanvasViewport.chromeMargin(chrome, canvas, gap)

    @Test
    fun `a rail down one edge counts from that edge, not from the opposite one`() {
        assertEquals(ViewSize(16.0, 16.0), margin(listOf(ViewRect(0.0, 0.0, 121.0, 393.0)), 16.0))
    }

    @Test
    fun `a rail inset from its edge counts its distance from that edge`() {
        assertEquals(75.0, margin(listOf(ViewRect(59.0, 0.0, 62.0, 393.0)), 16.0).width, 0.0)
    }

    @Test
    fun `the thickest piece of chrome sets the margin`() {
        val chrome = listOf(ViewRect(100.0, 0.0, 40.0, 393.0), ViewRect(0.0, 20.0, 852.0, 44.0))
        assertEquals(ViewSize(110.0, 30.0), margin(chrome, 10.0))
    }

    @Test
    fun `no canvas, no margin`() {
        val rail = ViewRect(0.0, 0.0, 50.0, 50.0)
        assertEquals(ViewSize.ZERO, CanvasViewport.chromeMargin(listOf(rail), ViewSize.ZERO, 16.0))
    }

    @Test
    fun `a fitted picture cannot be dragged on the axis it fits`() {
        assertEquals(ViewSize.ZERO, limit(1.0, ViewSize(16.0, 16.0)))
    }

    @Test
    fun `a thick margin is the floor while the overscroll is still small`() {
        val slack = (fitted.height * 1.1 - canvas.height) / 2
        assertEquals(slack + 150, limit(1.1, ViewSize(150.0, 150.0)).height, 0.0001)
    }

    @Test
    fun `a picture narrower than the canvas stays in the middle until it overflows`() {
        val limit = limit(1.2)
        assertEquals(0.0, limit.width, 0.0)
        assertTrue(limit.height > 0)
    }

    @Test
    fun `by one and a half a corner of the picture can be brought to the middle of the screen`() {
        val limit = limit(1.5, ViewSize(16.0, 16.0))
        assertEquals(fitted.width * 1.5 / 2, limit.width, 0.0001)
        assertEquals(fitted.height * 1.5 / 2, limit.height, 0.0001)
    }

    @Test
    fun `further zoom never lets a corner past the middle`() {
        assertEquals(ViewSize(fitted.width * 3, fitted.height * 3), limit(6.0, ViewSize(500.0, 500.0)))
    }

    @Test
    fun `the overscroll grows from nothing at 1x to its full size at one and a half`() {
        val slack = (fitted.height * 1.25 - canvas.height) / 2
        assertEquals(slack + canvas.height / 4, limit(1.25).height, 0.0001)
    }

    @Test
    fun `below fit the picture keeps a little travel that shrinks with the zoom`() {
        assertEquals(ViewSize(80.0, 80.0), limit(0.5))
        assertEquals(ViewSize.ZERO, limit(1.0))
    }

    @Test
    fun `clamping holds a pan inside the limit on each side`() {
        val limit = ViewSize(50.0, 20.0)
        assertEquals(ViewSize(50.0, -20.0), CanvasViewport.clamped(ViewSize(90.0, -90.0), limit))
        assertEquals(ViewSize(10.0, 5.0), CanvasViewport.clamped(ViewSize(10.0, 5.0), limit))
    }

    @Test
    fun `a pinch keeps the point under the fingers where it was`() {
        val centre = ViewPoint(600.0, 100.0)
        val result = CanvasViewport.pinched(PictureViewport(), 2.0, centre, canvas)
        assertEquals(2.0, result.zoom, 0.0)
        assertEquals(ViewSize(canvas.width / 2 - centre.x, canvas.height / 2 - centre.y), result.pan)
    }

    @Test
    fun `a pinch against the limit neither zooms nor slides the picture`() {
        val held = PictureViewport(CanvasViewport.MAXIMUM_ZOOM, ViewSize(30.0, 12.0))
        assertEquals(held, CanvasViewport.pinched(held, 1.5, ViewPoint(700.0, 50.0), canvas))
    }

    @Test
    fun `the zoom stays inside its range`() {
        assertEquals(0.75, CanvasViewport.clampedZoom(0.1), 0.0)
        assertEquals(8.0, CanvasViewport.clampedZoom(20.0), 0.0)
        assertEquals(3.0, CanvasViewport.clampedZoom(3.0), 0.0)
        assertEquals(8.0, CanvasViewport.wheeled(7.0, -2.0), 0.0)
        assertEquals(1.0, CanvasViewport.wheeled(1.0, 0.0), 0.0)
    }
}
