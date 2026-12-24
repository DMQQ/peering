package pl.dmq.peering.feature.remote

import pl.dmq.peering.wire.MosaicLayout

/** Where a mosaic's tiles are drawn, through the letterbox and the current zoom and pan. */
object MosaicHit {
    /** Where tile [index] is drawn on a picture shown at [shown], or null for an index the layout does not have. */
    fun tileRect(layout: MosaicLayout, shown: CanvasRect, index: Int): CanvasRect? {
        val tile = layout.tiles.getOrNull(index) ?: return null
        return CanvasRect(
            left = shown.left + tile.rect.x * shown.width,
            top = shown.top + tile.rect.y * shown.height,
            width = tile.rect.width * shown.width,
            height = tile.rect.height * shown.height,
        )
    }
}
