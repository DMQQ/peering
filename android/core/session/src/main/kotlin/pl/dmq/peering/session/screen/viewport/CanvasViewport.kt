package pl.dmq.peering.session.screen.viewport

import kotlin.math.exp
import kotlin.math.max
import kotlin.math.min

/** The zoom and pan rules of the remote picture. */
object CanvasViewport {
    /** Under 1 so the picture can be shrunk inside the screen, which also brings back edges a screen protector hides. */
    const val MINIMUM_ZOOM = 0.75
    const val MAXIMUM_ZOOM = 8.0

    /** How far past its own edge a zoomed picture may be dragged, as a share of the canvas. */
    private const val OVERSCROLL_SHARE = 0.5

    /** How far above 1x the zoom must be for the full overscroll to apply. */
    private const val OVERSCROLL_RAMP = 0.5

    /** Travel allowed around the centre when the picture is smaller than the canvas. */
    private const val UNDERFIT_TRAVEL = 80.0

    /** How far under 1x the drawn scale goes before the travel is spent. */
    private const val UNDERFIT_RANGE = 0.5

    fun clampedZoom(zoom: Double): Double = zoom.coerceIn(MINIMUM_ZOOM, MAXIMUM_ZOOM)

    /** The wheel's zoom after [step] (positive zooms out), within the limits. */
    fun wheeled(zoom: Double, step: Double): Double = clampedZoom(zoom * exp(-step))

    /** Thickness of the overlaid chrome plus [gap]. Each rect counts from the edge it sits nearest to. */
    fun chromeMargin(chrome: List<ViewRect>, canvas: ViewSize, gap: Double): ViewSize {
        if (canvas.width <= 0 || canvas.height <= 0) return ViewSize.ZERO
        var horizontal = 0.0
        var vertical = 0.0
        for (rect in chrome) {
            horizontal = max(horizontal, min(rect.left, canvas.width - rect.right))
            vertical = max(vertical, min(rect.top, canvas.height - rect.bottom))
        }
        return ViewSize(horizontal + gap, vertical + gap)
    }

    /**
     * How far the picture's centre may move from the canvas centre on each axis. [picture] is the drawn size at zoom 1,
     * [effectiveZoom] the scale it is actually drawn at.
     */
    fun panLimit(canvas: ViewSize, picture: ViewSize, effectiveZoom: Double, margin: ViewSize): ViewSize {
        if (canvas.width <= 0 || canvas.height <= 0) return ViewSize.ZERO
        fun limit(extent: Double, room: Double, floor: Double): Double {
            if (effectiveZoom > 1) {
                val slack = (extent * effectiveZoom - room) / 2
                val reach = room * OVERSCROLL_SHARE * min(1.0, (effectiveZoom - 1) / OVERSCROLL_RAMP)
                val cornerAtCentre = extent * effectiveZoom / 2
                return min(cornerAtCentre, if (slack > 0) slack + max(floor, reach) else reach)
            }
            return UNDERFIT_TRAVEL * ((1 - effectiveZoom) / UNDERFIT_RANGE).coerceIn(0.0, 1.0)
        }
        // A picture narrower than the screen stays in the middle: free to move sideways, a pinch slid a tall window off to one side.
        val isNarrow = effectiveZoom > 1 && picture.width * effectiveZoom <= canvas.width
        return ViewSize(
            if (isNarrow) 0.0 else limit(picture.width, canvas.width, margin.width),
            limit(picture.height, canvas.height, margin.height),
        )
    }

    // Adding 0.0 turns -0.0 into 0.0, which data class equality tells apart.
    fun clamped(pan: ViewSize, limit: ViewSize): ViewSize = ViewSize(
        min(max(pan.width, -limit.width), limit.width) + 0.0,
        min(max(pan.height, -limit.height), limit.height) + 0.0,
    )

    /**
     * A pinch step anchored on the fingers. The pan follows the scale that was actually applied. Not clamped: the pan
     * range moves with the zoom, and clamping mid pinch would snap the picture.
     */
    fun pinched(from: PictureViewport, factor: Double, centre: ViewPoint, canvas: ViewSize): PictureViewport {
        val after = clampedZoom(from.zoom * factor)
        val applied = if (from.zoom > 0) after / from.zoom else 1.0
        return PictureViewport(
            after,
            ViewSize(
                from.pan.width * applied + (centre.x - canvas.width / 2) * (1 - applied),
                from.pan.height * applied + (centre.y - canvas.height / 2) * (1 - applied),
            ),
        )
    }

    /**
     * How far to move a fitted picture up while something covers the bottom from [visibleBottom]: centred in the room
     * left, or [restingGap] above the cover, and to the top only when the room is too short for it.
     */
    fun keyboardLift(
        canvas: ViewSize,
        pixelSize: ViewSize?,
        effectiveZoom: Double,
        topInset: Double,
        visibleBottom: Double,
        restingGap: Double? = null,
    ): Double {
        if (effectiveZoom > FITTED_LIMIT) return 0.0
        val drawnHeight = CanvasGeometry.videoRect(canvas, pixelSize).height * effectiveZoom
        val drawnTop = (canvas.height - drawnHeight) / 2
        val slack = visibleBottom - topInset - drawnHeight - (restingGap ?: 0.0)
        val targetTop = when {
            slack <= 0 -> topInset
            restingGap == null -> topInset + slack / 2
            else -> topInset + slack
        }
        return max(0.0, drawnTop - targetTop)
    }

    /** How far to move a zoomed picture up: as much as is covered, but never so far that its bottom rises above [visibleBottom]. */
    fun zoomedKeyboardLift(
        canvas: ViewSize,
        pixelSize: ViewSize?,
        effectiveZoom: Double,
        panY: Double,
        visibleBottom: Double,
    ): Double {
        val drawnBottom = (canvas.height + CanvasGeometry.videoRect(canvas, pixelSize).height * effectiveZoom) / 2 + panY
        return max(0.0, min(canvas.height - visibleBottom, drawnBottom - visibleBottom))
    }

    /** At or under this drawn scale a picture counts as fitted: it is placed above the cover outright. */
    const val FITTED_LIMIT = 1.01
}
