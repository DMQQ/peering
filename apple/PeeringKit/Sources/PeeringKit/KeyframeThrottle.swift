import Foundation

/// Keeps keyframe requests from becoming a stream of keyframes. A keyframe is many times the size of a delta, so a viewer that cannot show frames and asks again and again makes the Mac spend its link on keyframes, which backs the link up and lowers the picture for everyone. A request that comes too soon is held until the interval has passed rather than refused, since the viewer still needs it.
public struct KeyframeThrottle: Sendable {
    public enum Decision: Equatable, Sendable {
        /// Ask the encoder now.
        case now
        /// Ask it once this long has passed.
        case wait(Duration)
        /// A held request already covers this one.
        case covered
    }

    public static let minimumInterval: Duration = .milliseconds(750)

    private var lastAsked: ContinuousClock.Instant?
    private var held = false

    public init() {}

    public mutating func decide(at now: ContinuousClock.Instant) -> Decision {
        if held { return .covered }
        guard let lastAsked, now - lastAsked < Self.minimumInterval else {
            lastAsked = now
            return .now
        }
        held = true
        return .wait(Self.minimumInterval - (now - lastAsked))
    }

    /// The held request is being made.
    public mutating func releaseHeld(at now: ContinuousClock.Instant) {
        held = false
        lastAsked = now
    }
}
