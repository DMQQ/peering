package pl.dmq.peering.session.screen.viewport

import pl.dmq.peering.wire.NormalizedPoint
import pl.dmq.peering.wire.NormalizedRect
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/** Where the video is drawn inside the canvas, and the way between a touch and a spot on the computer. */
object CanvasGeometry {
    fun videoRect(bounds: ViewSize, pixelSize: ViewSize?): ViewRect {
        if (pixelSize == null || !pixelSize.isPositive || !bounds.isPositive) {
            return ViewRect(0.0, 0.0, bounds.width, bounds.height)
        }
        val scale = min(bounds.width / pixelSize.width, bounds.height / pixelSize.height)
        val width = pixelSize.width * scale
        val height = pixelSize.height * scale
        return ViewRect((bounds.width - width) / 2, (bounds.height - height) / 2, width, height)
    }

    /** A touch as a normalized position, undoing the zoom and pan first. Null while there is nothing to map onto. */
    fun normalized(point: ViewPoint, bounds: ViewSize, pixelSize: ViewSize?, view: PictureViewport): NormalizedPoint? {
        val rect = mappable(bounds, pixelSize, view) ?: return null
        val x = (point.x - bounds.width / 2 - view.pan.width) / view.zoom + bounds.width / 2
        val y = (point.y - bounds.height / 2 - view.pan.height) / view.zoom + bounds.height / 2
        return NormalizedPoint(((x - rect.left) / rect.width).coerceIn(0.0, 1.0), ((y - rect.top) / rect.height).coerceIn(0.0, 1.0))
    }

    /** Where a normalized position is drawn. */
    fun point(normalized: NormalizedPoint, bounds: ViewSize, pixelSize: ViewSize?, view: PictureViewport): ViewPoint? {
        val rect = mappable(bounds, pixelSize, view) ?: return null
        val x = rect.left + normalized.x * rect.width
        val y = rect.top + normalized.y * rect.height
        return ViewPoint(
            (x - bounds.width / 2) * view.zoom + bounds.width / 2 + view.pan.width,
            (y - bounds.height / 2) * view.zoom + bounds.height / 2 + view.pan.height,
        )
    }

    /** As [point], for a rectangle, which is first held inside the picture. */
    fun rect(normalized: NormalizedRect, bounds: ViewSize, pixelSize: ViewSize?, view: PictureViewport): ViewRect? {
        val width = normalized.width.coerceIn(0.0, 1.0)
        val height = normalized.height.coerceIn(0.0, 1.0)
        val x = max(normalized.x, 0.0).coerceAtMost(1 - width)
        val y = max(normalized.y, 0.0).coerceAtMost(1 - height)
        val topLeft = point(NormalizedPoint(x, y), bounds, pixelSize, view) ?: return null
        val bottomRight = point(NormalizedPoint(x + width, y + height), bounds, pixelSize, view) ?: return null
        return ViewRect(
            min(topLeft.x, bottomRight.x),
            min(topLeft.y, bottomRight.y),
            abs(bottomRight.x - topLeft.x),
            abs(bottomRight.y - topLeft.y),
        )
    }

    /** How far a finger's movement carries a pointer, as a fraction of the computer's width and height. */
    fun normalizedTravel(delta: ViewSize, bounds: ViewSize, pixelSize: ViewSize?, zoom: Double): ViewSize {
        val rect = videoRect(bounds, pixelSize)
        if (rect.width <= 0 || rect.height <= 0 || zoom <= 0) return ViewSize.ZERO
        return ViewSize(delta.width / zoom / rect.width, delta.height / zoom / rect.height)
    }

    /** The viewport under which what [view] draws at [rect] covers [target]. */
    fun transform(rect: ViewRect, target: ViewRect, bounds: ViewSize, view: PictureViewport): PictureViewport? {
        if (!bounds.isPositive || view.zoom <= 0) return null
        if (rect.width <= 0 || rect.height <= 0 || target.width <= 0 || target.height <= 0) return null
        val centreX = bounds.width / 2
        val centreY = bounds.height / 2
        val midX = (rect.midX - centreX - view.pan.width) / view.zoom
        val midY = (rect.midY - centreY - view.pan.height) / view.zoom
        val scale = max(target.width / (rect.width / view.zoom), target.height / (rect.height / view.zoom))
        return PictureViewport(
            scale,
            ViewSize(target.midX - centreX - midX * scale, target.midY - centreY - midY * scale),
        )
    }

    /** Where a pinch with no point of the picture under it zooms about: the pointer as drawn, held on the canvas. */
    fun zoomAnchor(pointer: NormalizedPoint, bounds: ViewSize, pixelSize: ViewSize?, view: PictureViewport): ViewPoint {
        val drawn = point(pointer, bounds, pixelSize, view) ?: return ViewPoint(bounds.width / 2, bounds.height / 2)
        return ViewPoint(drawn.x.coerceIn(0.0, bounds.width), drawn.y.coerceIn(0.0, bounds.height))
    }

    private val ViewSize.isPositive: Boolean get() = width > 0 && height > 0

    private fun mappable(bounds: ViewSize, pixelSize: ViewSize?, view: PictureViewport): ViewRect? {
        if (!bounds.isPositive || view.zoom <= 0) return null
        return videoRect(bounds, pixelSize).takeIf { it.width > 0 && it.height > 0 }
    }
}
