import Foundation

/// Asks the Mac to describe the stream again when a ready session has had no description. The Mac sends it once, on the picture's lane, which over QUIC is a datagram: lost, every frame after it is dropped for want of a decoder and the screen stays on "no video" for good, while the frames themselves keep the picture watchdog satisfied.
public struct VideoConfigWatch: Sendable {
    /// Well past a round trip on any link a session can be ready on; a description normally lands within one.
    /// Not shorter: the Mac answers an ask by restarting its capture, which over LTE took longer than 1.5 s, so each ask cut short the answer to the one before.
    public static let waitBeforeAsking: TimeInterval = 3
    public static let asksAllowed = 2
    /// After the last ask goes unanswered this long the Mac is not going to describe it: a host whose network queue
    /// answers while its app is stuck held a phone on "no video" for most of a minute.
    public static let waitBeforeRedialling: TimeInterval = 6

    public enum Step: Sendable, Equatable { case wait, ask, redial }

    private var lastAskAt: TimeInterval?
    private var asks = 0
    private var hasRedialled = false

    public init() {}

    /// `now` and `readyAt` are monotonic seconds.
    public mutating func advance(now: TimeInterval, readyAt: TimeInterval?, hasConfig: Bool, applies: Bool) -> Step {
        guard applies, !hasConfig, let readyAt else {
            if hasConfig { reset() }
            return .wait
        }
        let sinceLast = now - (lastAskAt ?? readyAt)
        if asks < Self.asksAllowed {
            guard sinceLast >= Self.waitBeforeAsking else { return .wait }
            asks += 1
            lastAskAt = now
            return .ask
        }
        guard !hasRedialled, sinceLast >= Self.waitBeforeRedialling else { return .wait }
        hasRedialled = true
        return .redial
    }

    public mutating func reset() {
        lastAskAt = nil
        asks = 0
        hasRedialled = false
    }
}
