import CoreGraphics

/// Whether a press has become a drag: the pointer has been further than ``dragThreshold`` from where the button went down. It latches, so a drag that comes back to its start is still a drag.
public struct PressTravel: Sendable, Equatable {
    /// Points. Above the tremor of a finger holding still, below any move meant as one.
    static let dragThreshold: CGFloat = 4

    public let origin: CGPoint
    public private(set) var isDrag = false

    public init(from origin: CGPoint) {
        self.origin = origin
    }

    public mutating func moved(to point: CGPoint) {
        guard !isDrag else { return }
        isDrag = hypot(point.x - origin.x, point.y - origin.y) > Self.dragThreshold
    }
}
