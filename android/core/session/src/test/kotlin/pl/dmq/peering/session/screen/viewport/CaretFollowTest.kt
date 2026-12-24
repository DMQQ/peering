package pl.dmq.peering.session.screen.viewport

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.wire.NormalizedPoint
import pl.dmq.peering.wire.NormalizedRect

/** A 1512 by 982 point MacBook screen on a portrait phone, with the keyboard bar covering everything under 460. */
class CaretFollowTest {
    private val canvas = ViewSize(393.0, 852.0)
    private val pixels = ViewSize(3024.0, 1964.0)
    private val fit = PictureViewport()

    private fun follow(pointWidth: Double = 1512.0, visible: ViewRect = ViewRect(0.0, 60.0, 393.0, 400.0)) =
        CaretFollow(canvas, pixels, pointWidth, 1.0, visible)

    private fun placed(caret: NormalizedPoint, from: PictureViewport = fit, follow: CaretFollow = follow()): PictureViewport {
        val viewport = follow.viewport(caret, from)
        assertNotNull(viewport)
        return viewport!!
    }

    private fun drawn(caret: NormalizedPoint, at: PictureViewport): Pair<Double, Double> =
        CanvasGeometry.point(caret, canvas, pixels, at)!!.let { it.x to it.y }

    private fun pictureOn(at: PictureViewport): ViewRect =
        CanvasGeometry.rect(NormalizedRect(0.0, 0.0, 1.0, 1.0), canvas, pixels, at)!!

    @Test
    fun `a fitted picture zooms to readable text with the caret in the middle`() {
        val caret = NormalizedPoint(0.3, 0.6)

        val viewport = placed(caret)

        val (x, y) = drawn(caret, viewport)
        assertEquals(0.75 * 1512 / 393, viewport.zoom, 0.001)
        assertEquals(196.5, x, 0.5)
        assertEquals(260.0, y, 0.5)
    }

    @Test
    fun `a caret already shown leaves the picture alone`() {
        val viewport = placed(NormalizedPoint(0.3, 0.6))

        assertNull(follow().viewport(NormalizedPoint(0.3, 0.6), viewport))
        assertNull(follow().viewport(NormalizedPoint(0.33, 0.6), viewport))
    }

    @Test
    fun `typing past the edge slides the picture only as far as the caret went`() {
        val viewport = placed(NormalizedPoint(0.3, 0.6))
        val further = NormalizedPoint(0.45, 0.6)

        val moved = placed(further, viewport)

        // 28 percent in from the right of the 393 pixels visible, not back to the middle.
        assertEquals(393 * 0.72, drawn(further, moved).first, 0.5)
        assertEquals(viewport.zoom, moved.zoom, 0.0)
        assertEquals(viewport.pan.height, moved.pan.height, 0.0)
    }

    @Test
    fun `a keystroke mid glide moves the target on from where the glide is heading`() {
        val start = placed(NormalizedPoint(0.3, 0.6))
        val heading = placed(NormalizedPoint(0.45, 0.6), start)
        val midGlide = PictureViewport(heading.zoom, ViewSize((start.pan.width + heading.pan.width) / 2, heading.pan.height))

        val next = follow().viewport(NormalizedPoint(0.46, 0.6), midGlide, heading)

        assertTrue(next!!.pan.width < heading.pan.width)
    }

    @Test
    fun `a zoom the person chose is kept`() {
        val chosen = PictureViewport(zoom = 1.5)

        val moved = follow().viewport(NormalizedPoint(0.9, 0.9), chosen)

        assertEquals(1.5, moved!!.zoom, 0.0)
    }

    @Test
    fun `a picture already readable is not zoomed`() {
        // A screen 300 points wide is drawn larger than its own points when fitted.
        val viewport = follow(pointWidth = 300.0).viewport(NormalizedPoint(0.5, 0.2), fit)

        assertEquals(1.0, viewport?.zoom ?: 1.0, 0.0)
    }

    @Test
    fun `a caret at the computer's edge leaves no empty space in view`() {
        val viewport = placed(NormalizedPoint(0.02, 0.98))

        val picture = pictureOn(viewport)
        assertTrue(picture.left <= 0.001)
        assertTrue(picture.top + picture.height >= 459.999)
    }

    @Test
    fun `a caret at the computer's top comes down below chrome over the picture`() {
        // A pill floating over the picture down to 112, as the status pill does in portrait.
        val below = follow(visible = ViewRect(0.0, 112.0, 393.0, 348.0))
        val addressBar = NormalizedPoint(0.3, 0.06)

        val viewport = placed(addressBar, follow = below)

        assertEquals(112.0, pictureOn(viewport).top, 0.5)
        assertTrue(drawn(addressBar, viewport).second > 140)
    }

    @Test
    fun `a picture shorter than the visible area is centred in it`() {
        val kept = PictureViewport(zoom = 1.2)

        val viewport = placed(NormalizedPoint(0.5, 0.5), kept)

        val picture = pictureOn(viewport)
        assertEquals(260.0, picture.top + picture.height / 2, 0.5)
    }

    @Test
    fun `a character typed is not a jump`() {
        assertFalse(CaretFollow.isJump(NormalizedPoint(0.30, 0.6), NormalizedPoint(0.305, 0.6)))
        assertFalse(CaretFollow.isJump(NormalizedPoint(0.30, 0.6), NormalizedPoint(0.30, 0.62)))
    }

    @Test
    fun `a caret across the screen is a jump`() {
        assertTrue(CaretFollow.isJump(NormalizedPoint(0.30, 0.6), NormalizedPoint(0.05, 0.6)))
        assertTrue(CaretFollow.isJump(NormalizedPoint(0.30, 0.6), NormalizedPoint(0.30, 0.1)))
    }

    @Test
    fun `typing is answered at once, a jump waits and the first placement waits for the keyboard`() {
        val typed = NormalizedPoint(0.31, 0.6)
        val followed = NormalizedPoint(0.30, 0.6)

        assertEquals(50L, CaretFollow.delayMillis(typed, null, following = false))
        assertEquals(0L, CaretFollow.delayMillis(typed, followed, following = true))
        assertEquals(250L, CaretFollow.delayMillis(NormalizedPoint(0.8, 0.1), followed, following = true))
        assertEquals(0L, CaretFollow.delayMillis(typed, null, following = true))
    }
}
