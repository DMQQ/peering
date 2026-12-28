import Foundation

/// A single send timestamp cannot tell a reply from a late reply to the previous ping, and reports a slow round trip as fast.
public struct PingLedger: Equatable, Sendable {
    public struct Ping: Equatable, Sendable {
        public let sequence: UInt64
        public let sentAt: ContinuousClock.Instant
    }

    public private(set) var inFlight: [Ping] = []
    private var nextSequence: UInt64 = 0

    /// Four, which is four seconds at the one-second cadence: past that the link has stopped answering. An unanswered ping must never be reported as a round trip.
    public static let inFlightLimit = 4

    public init() {}

    public mutating func record(now: ContinuousClock.Instant) -> Ping {
        nextSequence += 1
        let ping = Ping(sequence: nextSequence, sentAt: now)
        inFlight.append(ping)
        if inFlight.count > Self.inFlightLimit {
            inFlight.removeFirst()
        }
        return ping
    }

    /// `sequence` is `nil` for an empty pong from a Mac that does not echo it: read as the oldest open ping.
    /// Older pings are discarded, so a lost ping never becomes a very fast one.
    public mutating func answered(sequence: UInt64?) -> Ping? {
        guard !inFlight.isEmpty else { return nil }

        let index: Int
        if let sequence {
            guard let found = inFlight.firstIndex(where: { $0.sequence == sequence }) else {
                return nil
            }
            index = found
        } else {
            index = 0
        }

        let ping = inFlight[index]
        inFlight.removeFirst(index + 1)
        return ping
    }
}

/// A duration, not a sample count: ten seconds so one bad round trip does not own the figure, yet it still describes now.
public struct LatencyWindow: Sendable {
    public struct Sample: Equatable, Sendable {
        public let at: ContinuousClock.Instant
        public let milliseconds: Double
    }

    public let length: Duration
    public private(set) var samples: [Sample] = []

    public init(length: Duration = .seconds(10)) {
        self.length = length
    }

    public mutating func add(_ milliseconds: Double, at now: ContinuousClock.Instant) {
        samples.append(Sample(at: now, milliseconds: milliseconds))
        samples.removeAll { now - $0.at > length }
    }

    /// A median: a mean lets one outlier drag the figure up, and the newest is a single instant on a link also carrying video.
    public var reported: Double? {
        guard !samples.isEmpty else { return nil }
        let sorted = samples.map(\.milliseconds).sorted()
        let middle = sorted.count / 2
        // Averaged for an even count rather than rounded up, which would bias the figure high.
        guard sorted.count.isMultiple(of: 2) else { return sorted[middle] }
        return (sorted[middle - 1] + sorted[middle]) / 2
    }
}

/// A connection can stop carrying without failing (network handover): nothing fails or completes, so the picture freezes on its last frame. Silence on the ping and pong is the only evidence.
public struct ControlSilence: Sendable {
    /// A little over `VideoFallbackPolicy.controlHealthWindow`: past that window the picture watchdog only stands aside, while this one ends the session. A QUIC session that loses its path moves back to the relay within about three seconds, so this leaves that its turn and no more.
    public static let defaultLimit: TimeInterval = 6

    /// The check runs twice a second, so a longer gap since the last one means the process itself was not running.
    public static let freezeGap: TimeInterval = 3

    /// How long the control channel may be quiet before the screen is said to be stale. Pings go out every second, so a healthy link is never quiet this long, and a path that moves to the relay is back well inside the session's own limit.
    public static let stallAfter: TimeInterval = 1.5

    /// Whether the link has been quiet long enough to say so, by the same baseline as ``judge(isReady:readyAt:lastReplyAt:restartedAt:previousCheckAt:now:)``.
    public func isStalled(isReady: Bool, readyAt: TimeInterval?, lastReplyAt: TimeInterval?, restartedAt: TimeInterval?, now: TimeInterval) -> Bool {
        guard isReady, let since = [lastReplyAt ?? readyAt, restartedAt].compactMap({ $0 }).max() else { return false }
        // The Mac starts its capture and encoder as the session opens, which can hold the first pong back past `stallAfter`; the reconnect card showed right after a healthy connect. A link that is truly dead still ends at `limit`.
        let allowed = lastReplyAt == nil && restartedAt == nil ? Self.firstAnswerGrace : Self.stallAfter
        return now - since > allowed
    }

    /// How long a session that has not been answered even once may stay quiet before it is called stale.
    public static let firstAnswerGrace: TimeInterval = 4

    /// A moving picture hides a short pong delay, not a long one: past this the control channel is stuck and taps go nowhere, so the screen says so though the picture moves.
    public static let stallDespitePictures: TimeInterval = 3

    public static func showsStall(routeAnswering: Bool, quietFor: TimeInterval) -> Bool {
        !routeAnswering || quietFor > stallDespitePictures
    }

    public enum Verdict: Equatable, Sendable {
        case healthy
        /// The silence is real time but the app was frozen for it: no ping went out and no pong was read, so it says nothing about the network.
        case resumedFromFreeze
        case expired
    }

    public let limit: TimeInterval

    public init(limit: TimeInterval = ControlSilence.defaultLimit) {
        self.limit = limit
    }

    /// `isReady` rather than "was ever ready", so a session that already ended is not judged again.
    /// Baseline is the last reply, or the moment the session became ready, or the moment a freeze ended if that is later.
    public func judge(
        isReady: Bool,
        readyAt: TimeInterval?,
        lastReplyAt: TimeInterval?,
        restartedAt: TimeInterval?,
        previousCheckAt: TimeInterval?,
        lastPictureAt: TimeInterval? = nil,
        moveUnderway: Bool = false,
        now: TimeInterval
    ) -> Verdict {
        guard isReady, let since = [lastReplyAt ?? readyAt, restartedAt].compactMap({ $0 }).max() else { return .healthy }
        let quiet = now - since
        guard quiet > limit else { return .healthy }
        if let previousCheckAt, now - previousCheckAt > Self.freezeGap { return .resumedFromFreeze }
        // Pongs queue behind a burst on the same connection while pictures keep arriving, and a move back to the relay is silent until it lands; both ended live sessions at six seconds.
        guard quiet <= Self.ceiling else { return .expired }
        if moveUnderway { return .healthy }
        if quiet <= Self.pictureCeiling, let lastPictureAt, now - lastPictureAt <= Self.pictureEvidence { return .healthy }
        return .expired
    }

    /// Past this, no picture or move keeps a session whose control channel is silent: input and every reply ride that channel.
    public static let ceiling: TimeInterval = 20

    /// Pictures arriving with no pong for this long is a stuck control channel, not a slow one: on 2026-12-09 the picture kept flowing over a working direct path for 20 s after a move while every tap went nowhere, and a redial fixed it in two. Pongs ride their own stream ahead of everything else, so a burst no longer delays them this long.
    public static let pictureCeiling: TimeInterval = 8

    /// A picture this recent proves the Mac is still sending to this phone.
    public static let pictureEvidence: TimeInterval = 3
}
