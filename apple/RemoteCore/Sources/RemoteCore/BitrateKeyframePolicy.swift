import Foundation

/// Whether a bitrate change should force a keyframe.
/// Forcing one on every change put a keyframe burst into the link about twice a second while the governor climbed, and on a cut straight into the queue the cut was meant to drain.
/// A cut needs none: `DataRateLimits` caps the encoder's output from the next frame. A large rise gets one, rarely, so the better picture arrives before the periodic keyframe.
public struct BitrateKeyframePolicy: Sendable {
    public static let riseFactor = 1.5
    public static let minimumGap: Duration = .seconds(5)

    private var appliedBitsPerSecond: Int?
    private var lastForcedAt: ContinuousClock.Instant?

    public init() {}

    public mutating func change(to bitsPerSecond: Int, now: ContinuousClock.Instant) -> Bool {
        defer { appliedBitsPerSecond = bitsPerSecond }
        guard let applied = appliedBitsPerSecond, applied > 0 else { return false }
        guard Double(bitsPerSecond) >= Double(applied) * Self.riseFactor else { return false }
        if let lastForcedAt, now - lastForcedAt < Self.minimumGap { return false }
        lastForcedAt = now
        return true
    }
}
