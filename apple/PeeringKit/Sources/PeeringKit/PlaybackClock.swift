import Foundation

/// How far a clip has run, at any instant: a player reports its position unevenly, and a bar drawn from the reports alone jumps.
public struct PlaybackClock: Equatable, Sendable {
    /// Past this the clip stalled or was sought, and the report is right.
    private static let tolerance: TimeInterval = 0.2

    private var startedAt: Date?
    private var length: TimeInterval = 0

    public init() {}

    public mutating func report(_ fraction: Double, length: TimeInterval, at date: Date) {
        let drift = abs(self.fraction(at: date) - fraction) * length
        if startedAt == nil || length != self.length || drift > Self.tolerance {
            startedAt = date - fraction * length
            self.length = length
        }
    }

    public mutating func reset() {
        startedAt = nil
    }

    public func fraction(at date: Date) -> Double {
        guard let startedAt, length > 0 else { return 0 }
        return min(max(date.timeIntervalSince(startedAt) / length, 0), 1)
    }
}
