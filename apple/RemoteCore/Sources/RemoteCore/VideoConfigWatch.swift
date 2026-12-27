import Foundation

/// Waits for a ready session's stream description and asks the Mac again while it is missing. What is missing decides how long.
///
/// Pictures arriving with no description means it was lost on the way: the Mac sends it once, on the picture's lane, which over QUIC is a datagram, and without it every frame is dropped for want of a decoder while the frames themselves keep the picture watchdog satisfied. Two quick asks, then a redial.
///
/// Nothing arriving at all means the Mac is connected and has not begun its stream. A Mac slow to start its capture was ended at ten seconds, and each redial made it start over, in a loop. So the wait is long and the asks few.
public struct VideoConfigWatch: Sendable {
    /// Well past a round trip on any link a session can be ready on; a description normally lands within one.
    /// Not shorter: the Mac answers an ask by restarting its capture, which over LTE took longer than 1.5 s, so each ask cut short the answer to the one before.
    public static let waitBeforeAsking: TimeInterval = 3
    /// For a description lost on the way.
    public static let asksAllowed = 2
    /// After the last ask for a lost description goes unanswered this long the Mac is not going to describe it: a host whose network queue
    /// answers while its app is stuck held a phone on "no video" for most of a minute.
    public static let waitBeforeRedialling: TimeInterval = 6
    /// How long a Mac that answers but has sent nothing is waited for. Each ask is given twice as long as the one before (asks at 3, 9 and 21 s), so the last has 24 s to be answered before this runs out.
    public static let patience: TimeInterval = 45

    public enum Step: Sendable, Equatable {
        case wait
        case ask
        /// The description was lost and asking did not bring it: end the session so a new one is dialled.
        case redial
        /// The Mac answered for the whole of ``patience`` and never began its stream.
        case giveUp
    }

    private var since: TimeInterval?
    private var lastLookAt: TimeInterval?
    private var lastAskAt: TimeInterval?
    private var asks = 0
    private var sawPictures = false
    private var hasEnded = false

    public init() {}

    /// `now` is monotonic seconds. `picturesArrive` says pictures have reached this session with no description to decode them by.
    public mutating func advance(now: TimeInterval, hasConfig: Bool, picturesArrive: Bool, applies: Bool) -> Step {
        guard applies, !hasConfig else {
            reset()
            return .wait
        }
        // A longer gap between looks than the watch ever leaves is the app not running, which the Mac holds the picture back from: that time is not the Mac failing to send.
        if let lastLookAt, now - lastLookAt > ControlSilence.freezeGap { reset() }
        lastLookAt = now
        if picturesArrive != sawPictures {
            reset()
            lastLookAt = now
            sawPictures = picturesArrive
        }
        guard !hasEnded else { return .wait }
        let since = self.since ?? now
        self.since = since
        return picturesArrive ? stepForLostDescription(now: now, since: since) : stepForUnstartedStream(now: now, since: since)
    }

    private mutating func stepForLostDescription(now: TimeInterval, since: TimeInterval) -> Step {
        let sinceLast = now - (lastAskAt ?? since)
        if asks < Self.asksAllowed {
            guard sinceLast >= Self.waitBeforeAsking else { return .wait }
            return ask(at: now)
        }
        guard sinceLast >= Self.waitBeforeRedialling else { return .wait }
        hasEnded = true
        return .redial
    }

    private mutating func stepForUnstartedStream(now: TimeInterval, since: TimeInterval) -> Step {
        if now - since >= Self.patience {
            hasEnded = true
            return .giveUp
        }
        guard now - (lastAskAt ?? since) >= Self.waitBeforeAsking * pow(2, Double(asks)) else { return .wait }
        return ask(at: now)
    }

    private mutating func ask(at now: TimeInterval) -> Step {
        asks += 1
        lastAskAt = now
        return .ask
    }

    public mutating func reset() {
        self = VideoConfigWatch()
    }
}
