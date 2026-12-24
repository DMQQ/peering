package pl.dmq.peering.session.screen.viewport

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import pl.dmq.peering.wire.NormalizedPoint
import pl.dmq.peering.wire.NormalizedRect

class CanvasGeometryTest {
    private val canvas = ViewSize(400.0, 800.0)
    private val mac = ViewSize(2880.0, 1800.0)

    private fun assertTouch(x: Double, y: Double, at: ViewPoint, zoom: Double = 1.0, pan: ViewSize = ViewSize.ZERO) {
        val point = CanvasGeometry.normalized(at, canvas, mac, PictureViewport(zoom, pan))!!
        assertEquals(x, point.x, 1e-9)
        assertEquals(y, point.y, 1e-9)
    }

    @Test
    fun `a zoom from the trackpad holds the pointer's spot still, and stays on screen when the pointer is off it`() {
        val pointer = NormalizedPoint(0.75, 0.5)
        assertEquals(ViewPoint(300.0, 400.0), CanvasGeometry.zoomAnchor(pointer, canvas, mac, PictureViewport()))
        val zoomed = PictureViewport(3.0, ViewSize(400.0, 0.0))
        assertEquals(ViewPoint(400.0, 400.0), CanvasGeometry.zoomAnchor(pointer, canvas, mac, zoomed))
        assertEquals(ViewPoint(0.0, 0.0), CanvasGeometry.zoomAnchor(pointer, ViewSize.ZERO, null, PictureViewport()))
    }

    @Test
    fun `a finger's travel is the same share of the picture wherever it starts, at any zoom`() {
        val delta = ViewSize(100.0, 25.0)
        val fitted = CanvasGeometry.normalizedTravel(delta, canvas, mac, 1.0)
        assertEquals(0.25, fitted.width, 1e-9)
        assertEquals(0.1, fitted.height, 1e-9)
        val zoomed = CanvasGeometry.normalizedTravel(delta, canvas, mac, 2.0)
        assertEquals(0.125, zoomed.width, 1e-9)
        assertEquals(0.05, zoomed.height, 1e-9)
    }

    @Test
    fun `with no picture to measure against, a finger carries the pointer nowhere`() {
        val delta = ViewSize(40.0, 40.0)
        assertEquals(ViewSize.ZERO, CanvasGeometry.normalizedTravel(delta, ViewSize.ZERO, mac, 1.0))
        assertEquals(ViewSize.ZERO, CanvasGeometry.normalizedTravel(delta, canvas, mac, 0.0))
    }

    @Test
    fun `unzoomed, the picture's corners and centre are the Mac's`() {
        assertEquals(ViewRect(0.0, 275.0, 400.0, 250.0), CanvasGeometry.videoRect(canvas, mac))
        assertTouch(0.5, 0.5, ViewPoint(200.0, 400.0))
        assertTouch(0.0, 0.0, ViewPoint(0.0, 275.0))
        assertTouch(1.0, 1.0, ViewPoint(400.0, 525.0))
        assertTouch(0.25, 0.25, ViewPoint(100.0, 337.5))
    }

    @Test
    fun `a touch on the letterbox bars stops at the picture's edge`() {
        assertTouch(0.5, 0.0, ViewPoint(200.0, 10.0))
        assertTouch(0.5, 1.0, ViewPoint(200.0, 790.0))
    }

    @Test
    fun `zoomed about the centre, the centre stays put and the rest spreads by the zoom`() {
        assertTouch(0.5, 0.5, ViewPoint(200.0, 400.0), zoom = 2.0)
        assertTouch(0.375, 0.5, ViewPoint(100.0, 400.0), zoom = 2.0)
        assertTouch(0.5, 0.625, ViewPoint(200.0, 462.5), zoom = 2.0)
    }

    @Test
    fun `panned, the touch lands on what was moved under it`() {
        assertTouch(0.375, 0.5, ViewPoint(200.0, 400.0), zoom = 2.0, pan = ViewSize(100.0, 0.0))
        assertTouch(0.5, 0.5 + 125.0 / 3 / 250, ViewPoint(200.0, 400.0), zoom = 3.0, pan = ViewSize(0.0, -125.0))
    }

    @Test
    fun `a spot drawn on the picture is the spot a touch there sends, at every zoom and pan`() {
        val cases = listOf(
            PictureViewport(1.0, ViewSize.ZERO),
            PictureViewport(1.5, ViewSize(40.0, -30.0)),
            PictureViewport(2.0, ViewSize(-180.0, 90.0)),
            PictureViewport(4.25, ViewSize(600.0, 300.0)),
        )
        val picture = CanvasGeometry.videoRect(canvas, mac)
        for (view in cases) {
            for (step in 0..8) {
                val share = step / 8.0
                val drawn = ViewPoint(
                    (picture.left + share * picture.width - 200) * view.zoom + 200 + view.pan.width,
                    (picture.top + share * picture.height - 400) * view.zoom + 400 + view.pan.height,
                )
                assertTouch(share, share, drawn, view.zoom, view.pan)
                val mapped = CanvasGeometry.point(NormalizedPoint(share, share), canvas, mac, view)!!
                assertEquals(drawn.x, mapped.x, 1e-6)
                assertEquals(drawn.y, mapped.y, 1e-6)
            }
        }
    }

    @Test
    fun `a picture taller than the canvas is pillarboxed instead, and maps the same way`() {
        val portrait = ViewSize(1000.0, 4000.0)
        assertEquals(ViewRect(100.0, 0.0, 200.0, 800.0), CanvasGeometry.videoRect(canvas, portrait))
        val point = CanvasGeometry.normalized(ViewPoint(150.0, 200.0), canvas, portrait, PictureViewport())!!
        assertEquals(0.25, point.x, 1e-9)
        assertEquals(0.25, point.y, 1e-9)
    }

    @Test
    fun `no size or zoom yet sends nothing rather than a guess`() {
        val origin = ViewPoint(0.0, 0.0)
        assertNull(CanvasGeometry.normalized(origin, ViewSize.ZERO, mac, PictureViewport()))
        assertNull(CanvasGeometry.normalized(origin, canvas, mac, PictureViewport(zoom = 0.0)))
    }

    @Test
    fun `a rectangle of the picture maps by its corners`() {
        val rect = CanvasGeometry.rect(NormalizedRect(0.25, 0.0, 0.5, 1.0), canvas, mac, PictureViewport())
        assertEquals(ViewRect(100.0, 275.0, 200.0, 250.0), rect)
    }

    @Test
    fun `a transform carries one drawn rectangle onto another`() {
        val before = PictureViewport(2.0, ViewSize(30.0, -40.0))
        val tile = NormalizedRect(0.5, 0.25, 0.25, 0.25)
        val drawn = CanvasGeometry.rect(tile, canvas, mac, before)!!
        val target = ViewRect(0.0, 275.0, 400.0, 250.0)
        val after = CanvasGeometry.transform(drawn, target, canvas, before)!!
        val moved = CanvasGeometry.rect(tile, canvas, mac, after)!!
        assertEquals(target.left, moved.left, 1e-6)
        assertEquals(target.top, moved.top, 1e-6)
        assertEquals(target.width, moved.width, 1e-6)
        assertNull(CanvasGeometry.transform(ViewRect(0.0, 0.0, 0.0, 0.0), target, canvas, before))
    }
}
