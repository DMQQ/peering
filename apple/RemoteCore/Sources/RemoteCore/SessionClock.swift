import Foundation

/// The one clock a session's timers read. It keeps counting while the device sleeps (`mach_continuous_time`, which `CLOCK_MONOTONIC` is not: time adjustments skew that one): the picture watchdog used `DispatchTime`, which stops then, so after minutes asleep a dead path looked seconds old and the frozen-app check never saw the gap.
enum SessionClock {
    static func nanoseconds() -> UInt64 {
        clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)
    }

    static func seconds() -> TimeInterval {
        TimeInterval(nanoseconds()) / 1_000_000_000
    }
}
