package pl.dmq.peering.feature.remote

import pl.dmq.peering.wire.CaptureSource
import pl.dmq.peering.wire.MosaicLayout
import pl.dmq.peering.wire.MosaicTile
import pl.dmq.peering.wire.NormalizedRect
import pl.dmq.peering.wire.PixelSize

/** Two windows side by side. */
internal fun mosaicOf(left: CaptureSource, right: CaptureSource) = MosaicLayout(
    PixelSize(1000.0, 500.0),
    listOf(MosaicTile(left, NormalizedRect(0.0, 0.0, 0.5, 1.0)), MosaicTile(right, NormalizedRect(0.5, 0.0, 0.5, 1.0))),
    15,
)
