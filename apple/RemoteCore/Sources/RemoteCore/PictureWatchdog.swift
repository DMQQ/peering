import Foundation

/// Catches a session whose control channel answers while no picture arrives, on the lanes `VideoFallbackPolicy` cannot help: a LAN socket that connected and stayed silent, and QUIC datagrams that stopped while the stream carrying control kept working.
///
/// A still screen is also silent, so silence alone proves nothing. The test is a keyframe request: a live lane answers it, a dead one does not. Answers lengthen the gap between requests, since a keyframe at 5K is a burst of megabytes, and only requests that go unanswered count toward giving up.
public struct PictureWatchdog: Sendable {
    /// Where the silence is counted from. A stream the Mac described but never sent a frame on (seen over Tailscale: 60 s of "Zero KB received") has no picture to count from, and the watchdog used to wait for one for ever; the clock starts at the session becoming ready instead.
    public static func silenceStart(lastPictureAt: TimeInterval?, readyAt: TimeInterval?, hasVideoConfig: Bool) -> TimeInterval? {
        lastPictureAt ?? (hasVideoConfig ? readyAt : nil)
    }

    public enum Decision: Sendable, Equatable {
        case none
        case requestKeyframe
        /// The lane is dead: end the session so the redial ladder builds a new one.
        case redial
    }

    public static let silenceBeforeAsking: TimeInterval = 2.5
    public static let longestGapBetweenAsks: TimeInterval = 60
    public static let unansweredAsksBeforeRedial = 3
    /// A control round trip this long means the link is saturated or slow, not dead: a keyframe is a burst of hundreds of kilobytes that takes longer than the gap to cross it, so an ask is not evidence the lane is gone, and another ask only queues a second burst behind the first.
    public static let slowLinkMilliseconds: Double = 1_000

    private var lastAskAt: TimeInterval?
    private var gap = PictureWatchdog.silenceBeforeAsking
    private var unansweredAsks = 0

    public init() {}

    /// `now` and the two timestamps are monotonic seconds.
    public mutating func advance(
        now: TimeInterval,
        lastPictureAt: TimeInterval?,
        lastControlReplyAt: TimeInterval?,
        controlRoundTripMilliseconds: Double? = nil,
        applies: Bool
    ) -> Decision {
        guard applies, let lastPictureAt else {
            lastAskAt = nil
            unansweredAsks = 0
            return .none
        }

        if let askedAt = lastAskAt, lastPictureAt > askedAt {
            if unansweredAsks > 0 {
                unansweredAsks = 0
                gap = min(gap * 2, Self.longestGapBetweenAsks)
            }
            // Pictures still coming after the answer are a moving screen, not a lane that only speaks when asked.
            if lastPictureAt > askedAt + 2 { gap = Self.silenceBeforeAsking }
        }

        guard now - lastPictureAt >= Self.silenceBeforeAsking else { return .none }
        // A control channel that is not answering is the silence watchdog's case, and redialling for it here would only race it.
        guard let lastControlReplyAt, now - lastControlReplyAt <= VideoFallbackPolicy.controlHealthWindow else {
            return .none
        }
        if let askedAt = lastAskAt, now - askedAt < gap { return .none }
        let slowLink = (controlRoundTripMilliseconds ?? 0) >= Self.slowLinkMilliseconds
        if !slowLink, unansweredAsks >= Self.unansweredAsksBeforeRedial { return .redial }

        lastAskAt = now
        if slowLink {
            gap = min(gap * 2, Self.longestGapBetweenAsks)
        } else {
            unansweredAsks += 1
        }
        return .requestKeyframe
    }

    public mutating func reset() {
        lastAskAt = nil
        gap = Self.silenceBeforeAsking
        unansweredAsks = 0
    }
}
