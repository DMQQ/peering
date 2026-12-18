import Foundation

/// How long frames took to encode since the last reading. Plain values: the encoder keeps one under its own lock.
public struct EncodeTimings: Sendable, Equatable {
    public struct Summary: Sendable, Equatable {
        public let frames: Int
        public let averageMilliseconds: Double
        public let maximumMilliseconds: Double
    }

    private var frames = 0
    private var totalMilliseconds = 0.0
    private var maximumMilliseconds = 0.0

    public init() {}

    public mutating func record(milliseconds: Double) {
        frames += 1
        totalMilliseconds += milliseconds
        maximumMilliseconds = max(maximumMilliseconds, milliseconds)
    }

    /// What was recorded since the last call, nil when no frame finished.
    public mutating func drain() -> Summary? {
        defer { self = EncodeTimings() }
        guard frames > 0 else { return nil }
        return Summary(frames: frames, averageMilliseconds: totalMilliseconds / Double(frames), maximumMilliseconds: maximumMilliseconds)
    }
}
