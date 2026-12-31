package pl.dmq.peering.session.screen.viewport

import pl.dmq.peering.wire.NormalizedPoint
import kotlin.math.max
import kotlin.math.min

/**
 * Slides a picture larger than the screen so a pointer steered from the phone stays in view. It moves only once the
 * pointer nears an edge, since holding the pointer centred moved the picture on every stroke.
 */
class PointerFollow(
    private val canvas: ViewSize,
    private val pixelSize: ViewSize?,
    private val baseScale: Double,
    /** The part of the canvas nothing covers. */
    private val visible: ViewRect,
) {
    /** How far to pan from [viewport] to keep [pointer] in view. */
    fun travel(pointer: NormalizedPoint, viewport: PictureViewport): ViewSize {
        val fitted = CanvasGeometry.videoRect(canvas, pixelSize)
        val scale = baseScale * viewport.zoom
        if (fitted.width <= 0 || fitted.height <= 0 || scale <= 0 || visible.width <= 0 || visible.height <= 0) return ViewSize.ZERO
        val across = Axis(canvas.width / 2, scale, viewport.pan.width, visible.left, visible.right)
        val down = Axis(canvas.height / 2, scale, viewport.pan.height, visible.top, visible.bottom)
        return ViewSize(
            across.travel(fitted.left + pointer.x * fitted.width, fitted.left, fitted.right),
            down.travel(fitted.top + pointer.y * fitted.height, fitted.top, fitted.bottom),
        )
    }

    private class Axis(val centre: Double, val scale: Double, val pan: Double, val start: Double, val end: Double) {
        private fun drawn(value: Double): Double = centre + (value - centre) * scale + pan

        /**
         * Capped by what is still hidden on that side, so the picture's edge never comes inside the screen. The cap is the
         * only test of whether there is anywhere to go: a picture shorter than the screen can still be left partly off it.
         */
        fun travel(point: Double, pictureStart: Double, pictureEnd: Double): Double {
            val at = drawn(point)
            val nearStart = start + (end - start) * EDGE_SHARE
            val nearEnd = end - (end - start) * EDGE_SHARE
            return when {
                at < nearStart -> min(nearStart - at, max(0.0, start - drawn(pictureStart)))
                at > nearEnd -> 0.0 - min(at - nearEnd, max(0.0, drawn(pictureEnd) - end))
                else -> 0.0
            }
        }
    }

    private companion object {
        /** How close to an edge of the visible area, as a share of its size, the pointer may come before the picture follows it. */
        const val EDGE_SHARE = 0.15
    }
}
