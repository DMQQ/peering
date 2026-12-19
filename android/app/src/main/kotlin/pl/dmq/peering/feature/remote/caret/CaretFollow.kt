package pl.dmq.peering.feature.remote.caret

import kotlin.math.abs
import pl.dmq.peering.feature.remote.CanvasRect
import pl.dmq.peering.feature.remote.CanvasViewport
import pl.dmq.peering.wire.NormalizedPoint

/**
 * Keeps the computer's text caret readable and in view while typing. A fitted picture is zoomed in once with the caret in
 * the middle; after that the picture moves only once the caret nears an edge of what is visible, and only as far as brings
 * it back, so typing along a line slides it gently instead of swinging it.
 *
 * The picture always covers the whole visible area: centring a caret near the computer's own edge pulled the picture's
 * edge into the middle of the phone and left half the screen empty. Positions are canvas pixels, the picture drawn at
 * [fitted] before the viewport's zoom and pan.
 *
 * @property fitted where the picture sits on the canvas at zoom 1.
 * @property pointWidth the computer's screen width in points, which says how far to zoom for its text to be readable.
 * @property visible the part of the canvas left uncovered while typing: below the status pill, above the keyboard bar.
 * @property pixelsPerDp canvas pixels in one dp, since text is readable by the size it is drawn at on the screen and not by its pixel count.
 */
internal class CaretFollow(
    private val fitted: CanvasRect,
    private val pointWidth: Double,
    private val visible: CanvasRect,
    private val pixelsPerDp: Double = 1.0,
) {
    /**
     * Where the picture should go to show [caret], or null when it already shows it. [heading] is where a glide is taking
     * the picture, if one is: the caret is judged against that, since the picture lags it mid-glide, and judged against
     * the picture a keystroke pulled the target back, so the picture stopped and started again with each one.
     */
    fun viewport(caret: NormalizedPoint, from: CanvasViewport, heading: CanvasViewport? = null): CanvasViewport? {
        val base = heading ?: from
        if (fitted.width <= 0 || fitted.height <= 0 || visible.width <= 0 || visible.height <= 0) return null
        val zoom = typingZoom(base.zoom)
        val rezoomed = zoom != base.zoom
        val next = CanvasViewport(
            zoom = zoom,
            panX = pan(fitted.left + caret.x * fitted.width, fitted.left, fitted.left + fitted.width, visible.left, visible.left + visible.width, base.panX, zoom, rezoomed),
            panY = pan(fitted.top + caret.y * fitted.height, fitted.top, fitted.top + fitted.height, visible.top, visible.top + visible.height, base.panY, zoom, rezoomed),
        )
        return next.takeIf { it != base }
    }

    private fun pan(
        caret: Double,
        pictureLow: Double,
        pictureHigh: Double,
        visibleLow: Double,
        visibleHigh: Double,
        current: Double,
        zoom: Double,
        rezoomed: Boolean,
    ): Double {
        val low = pictureLow * zoom
        val high = pictureHigh * zoom
        val span = visibleHigh - visibleLow
        // Narrower than the visible span, the picture can only be centred in it.
        if (high - low <= span) return (visibleLow + visibleHigh - low - high) / 2
        val pan = if (rezoomed) {
            (visibleLow + visibleHigh) / 2 - caret * zoom
        } else {
            val margin = span * EDGE_SHARE
            val at = caret * zoom + current
            current + maxOf(0.0, visibleLow + margin - at) - maxOf(0.0, at - (visibleHigh - margin))
        }
        return pan.coerceIn(visibleHigh - high, visibleLow - low)
    }

    /** Zoomed in only from the fit, and never out: a zoom the person chose is theirs. */
    private fun typingZoom(zoom: Double): Double {
        if (zoom > FITTED_ZOOM_LIMIT || pointWidth <= 0) return zoom
        val readable = READABLE_SCALE * pixelsPerDp * pointWidth / fitted.width
        return maxOf(zoom, readable.coerceIn(CanvasViewport.MIN_ZOOM, CanvasViewport.MAX_ZOOM))
    }

    companion object {
        /** One computer point drawn this many dp keeps 13-point form text readable. */
        private const val READABLE_SCALE = 0.75

        /** How close to an edge of the visible area, as a share of its size, the caret may come before the picture follows it. */
        private const val EDGE_SHARE = 0.28
        private const val FITTED_ZOOM_LIMIT = 1.01

        /**
         * Farther than this between two reports, as a share of the computer's screen, the caret did not move with typing:
         * it wrapped to a new line, or it is a terminal app's cursor parked for a moment while the app redraws.
         */
        private const val JUMP_SHARE = 0.05
        private const val FIRST_PLACEMENT_MILLIS = 50L
        private const val JUMP_MILLIS = 250L

        /** Whether the caret went from [followed] to [caret] in one jump rather than by typing. */
        fun isJump(followed: NormalizedPoint, caret: NormalizedPoint): Boolean =
            abs(caret.x - followed.x) > JUMP_SHARE || abs(caret.y - followed.y) > JUMP_SHARE

        /**
         * How long a caret report waits before the picture answers it. Typing is answered at once. A jump waits to see the
         * caret stay, since a terminal app redrawing parks its cursor elsewhere for a moment. The first placement waits for
         * the keyboard's end frame and the bar's first layout, which land a frame or two apart.
         */
        fun delayMillis(caret: NormalizedPoint?, followed: NormalizedPoint?, following: Boolean): Long {
            if (!following) return FIRST_PLACEMENT_MILLIS
            if (followed == null || caret == null || !isJump(followed, caret)) return 0
            return JUMP_MILLIS
        }
    }
}
