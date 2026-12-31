package pl.dmq.peering.session.screen.viewport

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.wire.NormalizedPoint

class PictureVisibleAreaTest {
    private fun bottom(cover: Double? = null, dock: Double? = null, dockShowing: Boolean = true): Double =
        PictureVisibleArea.bottom(canvasHeight = 800.0, coverTop = cover, dockTop = dock, dockIsShowing = dockShowing)

    @Test
    fun `with nothing at the foot it runs to the bottom of the canvas`() = assertEquals(800.0, bottom(), 0.0001)

    @Test
    fun `a sheet or the keyboard bar ends it at its top`() = assertEquals(500.0, bottom(cover = 500.0), 0.0001)

    @Test
    fun `the dock floating over the picture ends it at the dock's top`() = assertEquals(700.0, bottom(dock = 700.0), 0.0001)

    @Test
    fun `a dock that is not showing does not count, whatever frame it left behind`() {
        assertEquals(800.0, bottom(dock = 700.0, dockShowing = false), 0.0001)
        assertEquals(760.0, bottom(cover = 760.0, dock = 700.0, dockShowing = false), 0.0001)
    }

    @Test
    fun `of a sheet and the dock, the higher one is the edge`() {
        assertEquals(500.0, bottom(cover = 500.0, dock = 700.0), 0.0001)
        assertEquals(700.0, bottom(cover = 760.0, dock = 700.0), 0.0001)
    }

    @Test
    fun `a frame that is not inside the canvas is no edge`() {
        assertEquals(800.0, bottom(cover = 0.0, dock = 0.0), 0.0001)
        assertEquals(800.0, bottom(cover = -20.0, dock = 900.0), 0.0001)
        assertEquals(800.0, bottom(cover = 800.0, dock = 800.0), 0.0001)
    }

    @Test
    fun `upright the pill and the tabs float over the picture, so it starts under them`() =
        assertEquals(150.0, PictureVisibleArea.top(safeTop = 59.0, chromeBottom = 150.0, isSideways = false), 0.0001)

    @Test
    fun `the safe area's top stands in for chrome that is not reported or sits inside it`() {
        assertEquals(59.0, PictureVisibleArea.top(safeTop = 59.0, chromeBottom = null, isSideways = false), 0.0001)
        assertEquals(59.0, PictureVisibleArea.top(safeTop = 59.0, chromeBottom = 40.0, isSideways = false), 0.0001)
    }

    @Test
    fun `sideways the pill stands beside the picture, so it starts at the safe area's top`() {
        assertEquals(0.0, PictureVisibleArea.top(safeTop = 0.0, chromeBottom = 210.0, isSideways = true), 0.0001)
        assertEquals(21.0, PictureVisibleArea.top(safeTop = 21.0, chromeBottom = 210.0, isSideways = true), 0.0001)
    }

    @Test
    fun `upright, a pointer steered under the dock brings the picture up from under it`() {
        // 250 tall at three times is 750, drawn from 25 to 775: its foot is under a dock that starts at 700.
        val visible = ViewRect(0.0, 0.0, 400.0, bottom(dock = 700.0))
        val travel = PointerFollow(ViewSize(400.0, 800.0), ViewSize(1600.0, 1000.0), 1.0, visible)
            .travel(NormalizedPoint(0.5, 1.0), PictureViewport(3.0, ViewSize.ZERO))

        assertEquals(-75.0, travel.height, 0.0001)
    }
}
