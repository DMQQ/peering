import CoreGraphics
import Foundation

/// A rectangle in the canvas's own space: (0,0) at the top left of the canvas and (1,1) at its
/// bottom right, whatever the canvas's aspect ratio.
public struct NormalizedRect: Codable, Sendable, Equatable, Hashable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    /// Clamped copy, so a layout can describe nothing outside the canvas it is drawn in: the size is
    /// clamped first and the origin against what is left, rather than each of the four against 0…1,
    /// which would let `x: 0.9, width: 0.5` run to 1.4 and be drawn past the edge.
    public var clamped: NormalizedRect {
        let width = min(max(self.width, 0), 1)
        let height = min(max(self.height, 0), 1)
        return NormalizedRect(
            x: min(max(x, 0), 1 - width),
            y: min(max(y, 0), 1 - height),
            width: width,
            height: height
        )
    }

    public func pixels(in size: CGSize) -> CGRect {
        let rect = clamped
        return CGRect(
            x: rect.x * size.width,
            y: rect.y * size.height,
            width: rect.width * size.width,
            height: rect.height * size.height
        )
    }

    /// Whether a normalized point lands inside this rect, half-open on the far edges, so the point
    /// where two tiles meet belongs to exactly one.
    public func contains(_ point: NormalizedPoint) -> Bool {
        let rect = clamped
        return point.x >= rect.x && point.x < rect.x + rect.width
            && point.y >= rect.y && point.y < rect.y + rect.height
    }
}
