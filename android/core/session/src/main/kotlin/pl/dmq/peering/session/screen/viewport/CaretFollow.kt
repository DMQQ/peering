package pl.dmq.peering.session.screen.viewport

import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import pl.dmq.peering.wire.NormalizedPoint

/**
 * Keeps the computer's text caret readable and in view while typing. A fitted picture is zoomed in once with the caret in
 * the middle; after that it moves only once the caret nears an edge of what is visible, and only as far as brings it
 * back, so typing along a line slides the picture gently instead of swinging it.
 *
 * The picture always covers the whole visible area: centring a caret near the computer's own edge pulled the picture's
 * edge into the middle of the phone and left half the screen empty.
 */
data class CaretFollow(
    val canvas: ViewSize,
    val pixelSize: ViewSize?,
    /** The computer's screen width in points, which says how far to zoom for its text to be readable. */
    val pointWidth: Double,
    /** What the picture is scaled by under the user's zoom. */
    val baseScale: Double,
    /** The part of the canvas left uncovered while typing. */
    val visible: ViewRect,
) {
    /**
     * Where the picture should go to show [caret], or null when it already shows it. [heading] is where a glide is taking
     * the picture: judged against the picture, which lags it, a keystroke pulled the target back and the picture stopped
     * and started again with each one.
     */
    fun viewport(caret: NormalizedPoint, from: PictureViewport, heading: PictureViewport? = null): PictureViewport? {
        val base = heading ?: from
        val fitted = CanvasGeometry.videoRect(canvas, pixelSize)
        if (fitted.width <= 0 || fitted.height <= 0 || baseScale <= 0 || visible.width <= 0 || visible.height <= 0) return null
        val zoom = typingZoom(base.zoom, fitted.width)
        val scale = baseScale * zoom
        val rezoomed = zoom != base.zoom
        val across = Axis(fitted.left, fitted.width, canvas.width / 2, visible.left, visible.right)
        val down = Axis(fitted.top, fitted.height, canvas.height / 2, visible.top, visible.bottom)
        val next = PictureViewport(
            zoom,
            ViewSize(across.pan(caret.x, scale, rezoomed, base.pan.width), down.pan(caret.y, scale, rezoomed, base.pan.height)),
        )
        return next.takeIf { it != base }
    }

    /** One direction of the picture and of the visible area. */
    private class Axis(
        val pictureLow: Double,
        val extent: Double,
        val centre: Double,
        val visibleLow: Double,
        val visibleHigh: Double,
    ) {
        fun pan(caretShare: Double, scale: Double, rezoomed: Boolean, current: Double): Double {
            fun drawn(point: Double, panned: Double) = centre + (point - centre) * scale + panned
            val low = drawn(pictureLow, 0.0)
            val high = drawn(pictureLow + extent, 0.0)
            val span = visibleHigh - visibleLow
            // Narrower than the visible span, the picture can only be centred in it.
            if (high - low <= span) return (visibleLow + visibleHigh - low - high) / 2
            val caret = pictureLow + caretShare * extent
            val pan = if (rezoomed) {
                (visibleLow + visibleHigh) / 2 - drawn(caret, 0.0)
            } else {
                val margin = span * EDGE_SHARE
                val at = drawn(caret, current)
                current + max(0.0, visibleLow + margin - at) - max(0.0, at - (visibleHigh - margin))
            }
            return min(max(pan, visibleHigh - high), visibleLow - low)
        }
    }

    /** Zoomed in only from the fit, and never out: a zoom the user chose is theirs. */
    private fun typingZoom(zoom: Double, fittedWidth: Double): Double {
        if (zoom > CanvasViewport.FITTED_LIMIT || pointWidth <= 0) return zoom
        val readable = READABLE_SCALE * pointWidth / (fittedWidth * baseScale)
        return max(zoom, CanvasViewport.clampedZoom(readable))
    }

    companion object {
        /** One computer point drawn this many dp keeps 13 point form text readable. */
        private const val READABLE_SCALE = 0.75

        /** How close to an edge of the visible area, as a share of its size, the caret may come before the picture follows it. */
        private const val EDGE_SHARE = 0.28

        /**
         * Farther than this between two reports, as a share of the computer's screen, the caret did not move with typing:
         * it wrapped to a new line, or it is a terminal app's cursor parked for a moment while the app redraws.
         */
        private const val JUMP_SHARE = 0.05

        fun isJump(followed: NormalizedPoint, caret: NormalizedPoint): Boolean =
            abs(caret.x - followed.x) > JUMP_SHARE || abs(caret.y - followed.y) > JUMP_SHARE

        /**
         * How long a caret report waits before the picture answers it. Typing is answered at once. A jump waits to see the
         * caret stay. The first placement waits for the keyboard's end frame and the bar's first layout.
         */
        fun delayMillis(caret: NormalizedPoint?, followed: NormalizedPoint?, following: Boolean): Long {
            if (!following) return 50L
            if (followed == null || caret == null || !isJump(followed, caret)) return 0L
            return 250L
        }
    }
}
