import Foundation

/// A value that chases a target as a critically damped spring would, and keeps its speed when the target moves. A picture following a caret glides on through each keystroke instead of easing to a stop and starting again.
public struct SpringChase: Equatable, Sendable {
    public private(set) var value: Double
    public private(set) var velocity: Double = 0

    public init(value: Double) {
        self.value = value
    }

    /// Advances by `seconds` toward `target`. The exact solution of the spring rather than a numeric step, so a long frame cannot overshoot. `response` is the spring's period, as in SwiftUI's springs.
    public mutating func step(toward target: Double, by seconds: Double, response: Double) {
        guard seconds > 0, response > 0 else { return }
        let omega = 2 * Double.pi / response
        let offset = value - target
        let push = velocity + omega * offset
        let decay = exp(-omega * seconds)
        value = target + (offset + push * seconds) * decay
        velocity = (velocity - omega * push * seconds) * decay
    }

    /// Sets the value outright and stops: a finger or a hard reset takes the value over from the spring.
    public mutating func jump(to newValue: Double) {
        value = newValue
        velocity = 0
    }

    /// Close enough to `target`, and slow enough, that a jump to it the eye cannot see.
    public func hasSettled(at target: Double, within tolerance: Double) -> Bool {
        abs(value - target) < tolerance && abs(velocity) < tolerance * 10
    }
}
