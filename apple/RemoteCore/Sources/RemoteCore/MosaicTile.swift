import CoreGraphics
import Foundation

public struct MosaicTile: Codable, Sendable, Equatable, Hashable {
    public let source: CaptureSource
    public let rect: NormalizedRect

    public init(source: CaptureSource, rect: NormalizedRect) {
        self.source = source
        self.rect = rect
    }

    /// This tile's name: source and rect, rounded to a thousandth since floating-point round trips are not bit-exact.
    var stableID: String {
        func thousandths(_ value: Double) -> Int { Int((value * 1000).rounded()) }
        let rect = rect.clamped
        return "\(source.stableID)@\(thousandths(rect.x)),\(thousandths(rect.y)),"
            + "\(thousandths(rect.width)),\(thousandths(rect.height))"
    }
}
