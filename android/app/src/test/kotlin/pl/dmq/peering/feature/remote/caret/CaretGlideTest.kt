package pl.dmq.peering.feature.remote.caret

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.feature.remote.CanvasRect
import pl.dmq.peering.feature.remote.CanvasSize
import pl.dmq.peering.feature.remote.CanvasViewport
import pl.dmq.peering.feature.remote.aspectFitRect
import pl.dmq.peering.wire.NormalizedPoint
import pl.dmq.peering.wire.PixelSize

class CaretGlideTest {
    private val frame = 1.0 / 120

    @Test
    fun `the glide comes to rest exactly on its target`() {
        val target = CanvasViewport(2.9, -140.0, 30.0)
        val glide = CaretGlide(CanvasViewport())
        var last = glide.step(target, frame)

        repeat(600) { if (!last.settled) last = glide.step(target, frame) }

        assertTrue(last.settled)
        assertEquals(target, last.viewport)
    }

    /** Caret steps in computer points from typing recorded in Chrome, a backspace among them, at about seven keys a second. */
    private val typedSteps = listOf(
        10, 9, 8, 4, 9, 8, 3, 8, 7, 4, 9, 5, 8, 11, 8, 4, -8, 5, 8, 7, 5, 3, 8, 13, 8, 8, 4, 8, -4, 8, 8, 5, 4, 4, 9, 8, 4, 4, 8, 7,
    )

    /** Drives the glide the way the follower does, each caret judged from where the glide is heading, and returns the pan across at every frame. */
    private fun glideAcross(typing: List<Int>, firstKeyAfter: Int): List<Double> {
        val canvas = CanvasSize(393.0, 852.0)
        val follow = CaretFollow(aspectFitRect(PixelSize(3024.0, 1964.0), canvas)!!, 1512.0, CanvasRect(0.0, 59.0, 393.0, 405.0))
        var caret = NormalizedPoint(0.1, 0.25)
        var picture = CanvasViewport()
        var target = follow.viewport(caret, picture)!!
        var glide: CaretGlide? = CaretGlide(picture)
        val across = mutableListOf<Double>()
        fun run(frames: Int) = repeat(frames) {
            glide?.let { running ->
                val step = running.step(target, frame)
                picture = step.viewport
                if (step.settled) glide = null
            }
            across += picture.panX
        }
        run(firstKeyAfter)
        for (step in typing) {
            caret = NormalizedPoint(caret.x + step / 1512.0, caret.y)
            follow.viewport(caret, picture, heading = target)?.let { next ->
                target = next
                if (glide == null) glide = CaretGlide(picture)
            }
            run(18)
        }
        assertEquals(0.75 * 1512 / 393, picture.zoom, 0.01)
        return across
    }

    @Test
    fun `typing along a line glides the picture one way even through a backspace`() {
        val across = glideAcross(List(3) { typedSteps }.flatten(), firstKeyAfter = 120)

        val moves = across.drop(120).zipWithNext { before, after -> after - before }
        assertTrue(moves.all { it <= 0 })
        // Once following, it keeps moving until the typing ends rather than stepping along a keystroke at a time.
        val followingFrom = moves.indexOfFirst { it < -0.01 }
        assertTrue(followingFrom >= 0)
        assertEquals(0, moves.drop(followingFrom).count { it > -0.01 })
    }

    @Test
    fun `a keystroke during the zoom in does not stop it halfway`() {
        glideAcross(typedSteps, firstKeyAfter = 12)
    }
}
