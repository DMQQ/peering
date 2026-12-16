package pl.dmq.peering.feature.remote.caret

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.feature.remote.CanvasRect
import pl.dmq.peering.feature.remote.CanvasSize
import pl.dmq.peering.feature.remote.CanvasViewport
import pl.dmq.peering.feature.remote.aspectFitRect
import pl.dmq.peering.wire.NormalizedPoint
import pl.dmq.peering.wire.PixelSize

class CaretFollowerTest {
    private class FakeHost(override val fitted: CanvasRect?) : PictureViewportHost {
        override var viewport = CanvasViewport()
        var placements = 0

        override fun place(viewport: CanvasViewport) {
            this.viewport = viewport
            placements++
        }
    }

    private val frame = 16_000_000L
    private val host = FakeHost(aspectFitRect(PixelSize(3024.0, 1964.0), CanvasSize(393.0, 852.0)))
    private var inputs: CaretInputs? = CaretInputs(NormalizedPoint(0.3, 0.6), 1512.0, CanvasRect(0.0, 60.0, 393.0, 400.0))
    private var clock = 0L
    private val follower = CaretFollower(host, { clock }) { inputs }

    private fun caret(x: Double, y: Double = 0.6) = CaretInputs(NormalizedPoint(x, y), 1512.0, CanvasRect(0.0, 60.0, 393.0, 400.0))

    /** Runs frames until the glide rests, returning how many it took. */
    private fun glideToRest(): Int {
        var frames = 0
        while (follower.gliding && frames < MAX_FRAMES) {
            clock += frame
            follower.advance(clock)
            frames++
        }
        return frames
    }

    @Test
    fun `a caret report zooms the picture to readable text over a glide`() {
        follower.follow()

        assertTrue(follower.gliding)
        assertEquals(1.0, host.viewport.zoom, 0.0)
        val frames = glideToRest()

        assertTrue(frames in 2 until MAX_FRAMES)
        assertEquals(0.75 * 1512 / 393, host.viewport.zoom, 0.001)
        assertFalse(follower.gliding)
    }

    @Test
    fun `nothing moves while following does not apply`() {
        inputs = null

        follower.follow()

        assertFalse(follower.gliding)
        assertEquals(0, host.placements)
    }

    @Test
    fun `a caret that stays put does not start another glide`() {
        follower.follow()
        glideToRest()
        val placements = host.placements

        follower.follow()

        assertFalse(follower.gliding)
        assertEquals(placements, host.placements)
    }

    @Test
    fun `a keystroke mid glide moves the target without restarting the glide`() {
        follower.follow()
        repeat(3) { clock += frame; follower.advance(clock) }
        val midway = host.viewport
        inputs = caret(0.45)

        follower.follow()

        assertTrue(follower.gliding)
        assertEquals(midway, host.viewport)
        glideToRest()
        assertNotEquals(midway, host.viewport)
        assertFalse(follower.gliding)
    }

    @Test
    fun `moving the picture by hand stops the glide and following until resumed`() {
        follower.follow()
        clock += frame
        follower.advance(clock)

        follower.release()

        assertFalse(follower.gliding)
        assertTrue(follower.released)
        val held = host.viewport
        inputs = caret(0.45)
        follower.follow()
        assertEquals(held, host.viewport)
        assertFalse(follower.gliding)

        follower.resume()

        assertFalse(follower.released)
        assertTrue(follower.gliding)
    }

    @Test
    fun `closing the keyboard glides the picture back to where it was`() {
        follower.follow()
        glideToRest()

        follower.end(animated = true)
        glideToRest()

        assertEquals(CanvasViewport(), host.viewport)
        assertFalse(follower.gliding)
    }

    @Test
    fun `closing the keyboard without animation gives the picture back at once`() {
        follower.follow()
        glideToRest()

        follower.end(animated = false)

        assertEquals(CanvasViewport(), host.viewport)
        assertFalse(follower.gliding)
    }

    @Test
    fun `closing the keyboard leaves a picture the person moved where they put it`() {
        follower.follow()
        glideToRest()
        follower.release()
        val kept = host.viewport

        follower.end(animated = true)

        assertEquals(kept, host.viewport)
        assertFalse(follower.gliding)
        assertFalse(follower.released)
    }

    @Test
    fun `a replaced picture has nothing to give back`() {
        follower.follow()
        glideToRest()
        val zoomed = host.viewport

        follower.clear()
        follower.end(animated = false)

        assertEquals(zoomed, host.viewport)
    }

    @Test
    fun `a jump waits and a focus move makes the next caret a plain move`() {
        val far = NormalizedPoint(0.8, 0.1)
        assertEquals(50L, follower.settleMillis(far))
        follower.follow()
        glideToRest()

        assertEquals(250L, follower.settleMillis(far))
        follower.focusMoved()

        assertEquals(0L, follower.settleMillis(far))
    }

    private companion object {
        const val MAX_FRAMES = 600
    }
}
