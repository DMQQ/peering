import CoreGraphics
import Foundation

/// What a mosaic is: canvas, tiles and redraw rate. The canvas is part of its identity, see ``CaptureSource/stableID``.
public struct MosaicLayout: Codable, Sendable, Equatable, Hashable {
    /// The most tiles one mosaic may have. Nine, so a tile at the canvas cap is still 853×480 and legible. The host trims rather than refuses.
    public static let maximumTileCount = 9

    /// The tile count alone bounds nothing: one tile over a 7680×4320 canvas is a quarter of a billion pixels a second.
    public static let maximumCanvasPixels = 2560 * 1440

    /// The area budget alone lets a 1e13 by 1 canvas through (the short side is floored at 2 afterwards), and the encoder traps converting such a width.
    public static let maximumCanvasSide: CGFloat = 8192

    public let canvas: CGSize
    public let tiles: [MosaicTile]
    public let frameRate: Int

    public static let minimumFrameRate = 5
    public static let maximumFrameRate = 30

    public init(canvas: CGSize, tiles: [MosaicTile], frameRate: Int) {
        self.canvas = canvas
        self.tiles = tiles
        self.frameRate = frameRate
    }

    private static func sanitisedSide(_ value: CGFloat) -> CGFloat {
        guard value.isFinite else { return 2 }
        return min(max(2, value.rounded(.down)), maximumCanvasSide)
    }

    /// What a host will actually build, or `nil` when there is no mosaic. Trimmed rather than refused, since the layout comes from an untrusted device; the canvas is clamped by area, so 4000×300 fits the budget unreshaped.
    public var validated: MosaicLayout? {
        guard !tiles.isEmpty else { return nil }

        let width = Self.sanitisedSide(canvas.width)
        let height = Self.sanitisedSide(canvas.height)
        let pixels = width * height
        let budget = CGFloat(Self.maximumCanvasPixels)
        let scale = pixels > budget ? (budget / pixels).squareRoot() : 1
        // Even, because the encoder rounds down to even and the client's tile rects were measured
        // against what it asked for: an odd canvas is a picture a pixel narrower than the tiles.
        func even(_ value: CGFloat) -> CGFloat {
            max(2, ((value * scale).rounded(.down) / 2).rounded(.down) * 2)
        }

        return MosaicLayout(
            canvas: CGSize(width: even(width), height: even(height)),
            tiles: Array(tiles.prefix(Self.maximumTileCount)).map {
                MosaicTile(source: $0.source, rect: $0.rect.clamped)
            },
            frameRate: min(max(frameRate, Self.minimumFrameRate), Self.maximumFrameRate)
        )
    }
}
