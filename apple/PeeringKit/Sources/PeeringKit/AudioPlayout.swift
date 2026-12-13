/// How far ahead of the speaker the phone keeps the Mac's sound. Scheduling each frame the moment it arrived let one late spike become delay for the rest of the session (playback could only ever fall further behind) and left a cut every time a frame came later than the little already queued.
///
/// So playback starts only once ``primeSeconds`` is queued, and starts that way again after the queue runs dry; and a frame that would put more than ``ceilingSeconds`` ahead is dropped, which is a short skip instead of lasting delay.
public struct AudioPlayout: Sendable, Equatable {
    public static let primeSeconds = 0.06
    public static let ceilingSeconds = 0.18

    public enum Decision: Equatable, Sendable {
        case drop
        case schedule
        /// Schedule it, then start the player: enough is now queued to ride out ordinary jitter.
        case scheduleAndStart
    }

    public private(set) var scheduledSeconds = 0.0
    public private(set) var isPlaying = false
    public private(set) var underruns = 0
    public private(set) var dropped = 0
    /// Bumped by ``reset()``: frames scheduled before it finish (or are flushed) afterwards, and must not count against what was scheduled since.
    public private(set) var generation = 0

    public init() {}

    public mutating func arrived(lasting seconds: Double) -> Decision {
        guard seconds > 0, seconds.isFinite else { return .drop }
        guard scheduledSeconds + seconds <= Self.ceilingSeconds else {
            dropped += 1
            return .drop
        }
        scheduledSeconds += seconds
        guard !isPlaying, scheduledSeconds >= Self.primeSeconds else { return .schedule }
        isPlaying = true
        return .scheduleAndStart
    }

    /// A frame from `generation` finished playing. True when that emptied the queue: the player should pause and wait to be primed again, so the next arrivals have slack.
    public mutating func played(lasting seconds: Double, generation: Int) -> Bool {
        guard generation == self.generation else { return false }
        scheduledSeconds = max(0, scheduledSeconds - seconds)
        guard isPlaying, scheduledSeconds < 0.0005 else { return false }
        isPlaying = false
        underruns += 1
        return true
    }

    /// The player was stopped (mute, a route change): whatever was scheduled is gone.
    public mutating func reset() {
        scheduledSeconds = 0
        isPlaying = false
        generation &+= 1
    }
}
