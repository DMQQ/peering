import Foundation

/// The pointer pad's drifting swell: full while the pad is in use, faded out a few seconds after the last touch, then at rest so nothing redraws.
///
/// Trap: left running, the swell redrew the whole pad thirty times a second for as long as it was on screen, about 7% of a core on the main thread with nobody touching it.
public struct PadSwell: Sendable, Equatable {
    /// How long the swell stays full after the last finger leaves.
    public static let linger: TimeInterval = 3
    /// How long it then takes to fade to stillness.
    public static let settle: TimeInterval = 1.2
    /// How long it takes to come up from stillness.
    public static let rise: TimeInterval = 0.4

    /// True once the swell has faded out: the pad draws still and needs no clock.
    public private(set) var isAtRest = false
    private var roseAt: Date
    /// When the last finger left, nil while one is down.
    private var liftedAt: Date?

    /// A pad plays its swell once on appearing, as a sign of life.
    public init(shownAt now: Date) {
        roseAt = now
        liftedAt = now
    }

    /// A finger landed on the pad, or the last one left it.
    public mutating func touched(_ isTouched: Bool, at now: Date) {
        wake(at: now)
        liftedAt = isTouched ? nil : now
    }

    /// A press sent a ring out. It counts as use even when no finger is reported down.
    public mutating func pressed(at now: Date) {
        wake(at: now)
        if liftedAt != nil { liftedAt = now }
    }

    /// When the pad may come to rest, nil while a finger is down or it already has.
    public var restsAt: Date? {
        guard !isAtRest, let liftedAt else { return nil }
        return liftedAt.addingTimeInterval(Self.linger + Self.settle)
    }

    /// Comes to rest if that is due.
    public mutating func settle(at now: Date) {
        guard let restsAt, now >= restsAt else { return }
        isAtRest = true
    }

    /// 0 for a still pad, 1 for the full swell.
    public func strength(at now: Date) -> Double {
        guard !isAtRest else { return 0 }
        let risen = Self.eased(now.timeIntervalSince(roseAt) / Self.rise)
        guard let liftedAt else { return risen }
        let faded = Self.eased((now.timeIntervalSince(liftedAt) - Self.linger) / Self.settle)
        return risen * (1 - faded)
    }

    private mutating func wake(at now: Date) {
        guard isAtRest else { return }
        isAtRest = false
        roseAt = now
    }

    private static func eased(_ progress: Double) -> Double {
        let t = min(max(progress, 0), 1)
        return t * t * (3 - 2 * t)
    }
}
