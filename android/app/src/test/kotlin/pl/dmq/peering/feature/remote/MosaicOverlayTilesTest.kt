package pl.dmq.peering.feature.remote

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.wire.CaptureSource

class MosaicOverlayTilesTest {
    private val left = CaptureSource.Window(1)
    private val layout = mosaicOf(left, CaptureSource.Window(2))
    private val shown = CanvasRect(0.0, 250.0, 1000.0, 500.0)

    @Test
    fun `overlay tiles carry names, a close button, and follow a lifted tile`() {
        val still = overlayTiles(layout, shown, null, 1.0) { if (it == left) "Notes" else null }

        assertEquals("Notes", still[0].title)
        assertTrue(still.all { it.showsTitle && it.showsClose })
        assertEquals(CanvasRect(0.0, 250.0, 500.0, 500.0), still[0].rect)

        val lifted = overlayTiles(layout, shown, MosaicDrag(0, 1, 700.0, 300.0), 1.0) { null }
        assertEquals(450.0, lifted[0].rect.left, 0.001)
        assertTrue(lifted[0].held)
        assertTrue(lifted[1].target)
        assertTrue(lifted.none { it.showsClose })
    }

    @Test
    fun `a small tile gets neither a name nor a close button`() {
        val tiles = overlayTiles(layout, CanvasRect(0.0, 250.0, 200.0, 100.0), null, 1.0) { "Notes" }

        assertTrue(tiles.none { it.showsTitle || it.showsClose })
    }
}
