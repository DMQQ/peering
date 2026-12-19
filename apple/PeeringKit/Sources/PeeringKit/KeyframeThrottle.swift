import Foundation

/// Keeps keyframe requests from becoming a stream of keyframes. A keyframe is many times the size of a delta, so a viewer that cannot show frames and asks again and again makes the Mac spend its link on keyframes, which backs the link up and lowers the picture for everyone. A request over the allowance is held until it fits rather than refused, since the viewer still needs it.
/// A few are let through at once: a viewer joining legitimately asks several times in its first second, and holding those delayed the first picture.
public struct KeyframeThrottle: Sendable {
    public enum Decision: Equatable, Sendable {
        /// Ask the encoder now.
        case now
        /// Ask it once this long has passed.
        case wait(Duration)
        /// A held request already covers this one.
        case covered
    }

    public static let burst = 3
    public static let window: Duration = .seconds(3)

    private var asked: [ContinuousClock.Instant] = []
    private var held = false

    public init() {}

    public mutating func decide(at now: ContinuousClock.Instant) -> Decision {
        if held { return .covered }
        asked.removeAll { now - $0 >= Self.window }
        guard asked.count >= Self.burst, let oldest = asked.first else {
            asked.append(now)
            return .now
        }
        held = true
        return .wait(Self.window - (now - oldest))
    }

    /// The held request is being made.
    public mutating func releaseHeld(at now: ContinuousClock.Instant) {
        held = false
        asked.removeAll { now - $0 >= Self.window }
        asked.append(now)
    }
}
