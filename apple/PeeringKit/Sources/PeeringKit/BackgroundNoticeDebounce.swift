import Foundation

/// Decides when the Mac is told the app left the foreground. `.inactive` also covers Control Center, a Face ID prompt and the app switcher, which return within moments and must not pause the Mac's picture; only `.background`, or an `.inactive` that lasts, does.
public struct BackgroundNoticeDebounce: Equatable, Sendable {
    /// Long enough for a Face ID prompt, which takes a second or two and must not pause the Mac's picture and restart its encoder.
    public static let inactiveDelay: TimeInterval = 3

    public enum Action: Equatable, Sendable {
        case none
        case tell(background: Bool)
        /// Ask again at this time with ``fire(now:)``.
        case wait(until: ContinuousClock.Instant)
    }

    private var inactiveSince: ContinuousClock.Instant?
    /// True from launch and from `.background` until the next `.active` is taken as the return. An `.active` after only an `.inactive` (Face ID, Control Center) is not one.
    private var awayInBackground = true
    /// Our own Face ID or passcode sheet keeps the scene inactive for as long as the person takes, so it never counts as leaving.
    private var ownPromptIsUp = false

    public init() {}

    public mutating func becameInactive(now: ContinuousClock.Instant) -> Action {
        if inactiveSince == nil { inactiveSince = now }
        guard !ownPromptIsUp else { return .none }
        return .wait(until: (inactiveSince ?? now) + .seconds(Self.inactiveDelay))
    }

    /// An inactive that outlasts the prompt (cancelled, then Control Center) is timed from the prompt's end.
    public mutating func ownPromptChanged(isUp: Bool, now: ContinuousClock.Instant) -> Action {
        ownPromptIsUp = isUp
        guard !isUp, inactiveSince != nil else { return .none }
        inactiveSince = now
        return .wait(until: now + .seconds(Self.inactiveDelay))
    }

    public mutating func becameBackground() -> Action {
        inactiveSince = nil
        awayInBackground = true
        return .tell(background: true)
    }

    public mutating func becameActive() -> Action {
        inactiveSince = nil
        return .tell(background: false)
    }

    /// Whether this `.active` follows a real stay in the background, so the sessions need checking and the picture restoring, and not just a Face ID prompt that came straight back.
    public mutating func takesBackgroundReturn() -> Bool {
        defer { awayInBackground = false }
        return awayInBackground
    }

    /// The delay ran out. Does nothing when the app came back first.
    public mutating func fire(now: ContinuousClock.Instant) -> Action {
        guard !ownPromptIsUp, let since = inactiveSince, now >= since + .seconds(Self.inactiveDelay) else { return .none }
        inactiveSince = nil
        return .tell(background: true)
    }
}
