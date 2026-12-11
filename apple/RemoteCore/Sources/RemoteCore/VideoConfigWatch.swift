import Foundation

/// Asks the Mac to describe the stream again when a ready session has had no description. The Mac sends it once, on the picture's lane, which over QUIC is a datagram: lost, every frame after it is dropped for want of a decoder and the screen stays on "no video" for good, while the frames themselves keep the picture watchdog satisfied.
public struct VideoConfigWatch: Sendable {
    /// Well past a round trip on any link a session can be ready on; a description normally lands within one.
    public static let waitBeforeAsking: TimeInterval = 1.5
    /// An ask that changes nothing twice is not a lost datagram, and the picture watchdog and silence checks own that case.
    public static let asksAllowed = 2

    private var lastAskAt: TimeInterval?
    private var asks = 0

    public init() {}

    /// Whether to ask now. `now` and `readyAt` are monotonic seconds.
    public mutating func advance(now: TimeInterval, readyAt: TimeInterval?, hasConfig: Bool, applies: Bool) -> Bool {
        guard applies, !hasConfig, let readyAt else {
            if hasConfig { reset() }
            return false
        }
        guard asks < Self.asksAllowed, now - (lastAskAt ?? readyAt) >= Self.waitBeforeAsking else { return false }
        asks += 1
        lastAskAt = now
        return true
    }

    public mutating func reset() {
        lastAskAt = nil
        asks = 0
    }
}
