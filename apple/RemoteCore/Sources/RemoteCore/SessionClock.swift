import Foundation

/// The one clock a session's timers read. It keeps counting while the device sleeps (`mach_continuous_time`, which `CLOCK_MONOTONIC` is not: time adjustments skew that one): the picture watchdog used `DispatchTime`, which stops then, so after minutes asleep a dead path looked seconds old and the frozen-app check never saw the gap.
enum SessionClock {
    static func nanoseconds() -> UInt64 {
        clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)
    }

    static func seconds() -> TimeInterval {
        TimeInterval(nanoseconds()) / 1_000_000_000
    }

    /// One moment on both scales. `ContinuousClock` reads this same clock, so the pair turns a stamp of either kind into the other, for the timers that still count in seconds beside the ones that hold instants.
    private static let anchor: (seconds: TimeInterval, instant: ContinuousClock.Instant) = (seconds(), .now)

    /// `seconds()` as an instant. Read through the anchor rather than off `ContinuousClock`, so a stamp turned back into seconds lands where a reading of `seconds()` at that moment would have.
    static var now: ContinuousClock.Instant { instant(atSeconds: seconds()) }

    static func instant(atSeconds seconds: TimeInterval) -> ContinuousClock.Instant {
        anchor.instant + .seconds(seconds - anchor.seconds)
    }

    static func seconds(at instant: ContinuousClock.Instant) -> TimeInterval {
        anchor.seconds + (instant - anchor.instant).seconds
    }
}
