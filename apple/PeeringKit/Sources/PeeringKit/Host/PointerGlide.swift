import CoreGraphics
import Foundation

/// Carries the Mac's pointer to each place the phone names instead of jumping there. The phone sends 60 places a second and the network delivers them unevenly, so posting each as it came moved the pointer in visible steps.
public struct PointerGlide: Sendable, Equatable {
    /// How long most of the way takes: under a frame at 60 Hz, so the pointer trails the finger by no more than that.
    private static let timeConstant = 0.012
    /// This near it is there, and the glide ends.
    private static let arrived: CGFloat = 0.5

    public private(set) var position: CGPoint
    public private(set) var target: CGPoint

    public init(from position: CGPoint, to target: CGPoint) {
        self.position = position
        self.target = target
    }

    public var isMoving: Bool { position != target }

    public mutating func aim(at target: CGPoint) { self.target = target }

    /// The same path whatever the rate it is stepped at, so a late timer catches up rather than falls behind.
    public mutating func step(by seconds: TimeInterval) {
        guard isMoving else { return }
        let share = 1 - exp(-max(0, seconds) / Self.timeConstant)
        position.x += (target.x - position.x) * share
        position.y += (target.y - position.y) * share
        if hypot(target.x - position.x, target.y - position.y) < Self.arrived { position = target }
    }
}
