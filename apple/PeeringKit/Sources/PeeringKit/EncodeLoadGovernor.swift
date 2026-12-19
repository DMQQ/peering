import Foundation

/// Steps the frame rate down when encoding a frame takes most of the time between frames, and back up after a calm spell. A Mac busy with a build or a call finishes frames late, which shows as stutter and latency on the phone; fewer, on-time frames look better than many late ones.
public struct EncodeLoadGovernor: Sendable {
    public static let steps = [60, 45, 30, 24]
    /// An encoder works several frames deep, so a frame takes longer than the gap between frames even when nothing is wrong: about 11 ms at 120 fps, where the gap is 8. Time is judged against this at the least, which only an encoder falling behind exceeds.
    static let latencyFloorMilliseconds = 25.0
    /// The share of a frame's time the encoder may use before the rate steps down.
    static let strainedShare = 0.8
    /// The share it must fall under before the rate steps up.
    static let calmShare = 0.5
    static let strainedSamplesToStepDown = 2
    static let calmSamplesToStepUp = 8

    /// The rate the governor holds the stream to; nil while it has nothing to say.
    public private(set) var framesPerSecondCap: Int?
    private var strained = 0
    private var calm = 0

    public init() {}

    /// How long a frame may take at this rate before it counts as strained.
    public static func budgetMilliseconds(framesPerSecond: Int) -> Double {
        max(1000 / Double(max(framesPerSecond, 1)), latencyFloorMilliseconds)
    }

    /// One reading a second. `framesPerSecond` is the rate being produced, which sets how long a frame may take.
    /// Returns the new cap when it changed.
    public mutating func observe(averageEncodeMilliseconds: Double, framesPerSecond: Int) -> Int?? {
        guard framesPerSecond > 0 else { return nil }
        let budget = Self.budgetMilliseconds(framesPerSecond: framesPerSecond)
        let share = averageEncodeMilliseconds / budget
        if share >= Self.strainedShare {
            calm = 0
            strained += 1
            guard strained >= Self.strainedSamplesToStepDown else { return nil }
            strained = 0
            return steppedDown(from: framesPerSecond)
        }
        strained = 0
        guard framesPerSecondCap != nil, share < Self.calmShare else {
            calm = 0
            return nil
        }
        calm += 1
        guard calm >= Self.calmSamplesToStepUp else { return nil }
        calm = 0
        return steppedUp()
    }

    private mutating func steppedDown(from current: Int) -> Int?? {
        let held = min(framesPerSecondCap ?? current, current)
        guard let lower = Self.steps.first(where: { $0 < held }) else { return nil }
        framesPerSecondCap = lower
        return .some(lower)
    }

    private mutating func steppedUp() -> Int?? {
        guard let held = framesPerSecondCap else { return nil }
        let higher = Self.steps.last { $0 > held }
        framesPerSecondCap = higher == Self.steps.first ? nil : higher
        return .some(framesPerSecondCap)
    }
}
