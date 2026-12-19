import Foundation
import PeeringKit

/// What the host decides once a second about its own load, and the system's promise that it will not be slowed while a phone is watching. The frame-rate rules are in ``HostLoadPolicy`` and ``EncodeLoadGovernor``.
/// `@unchecked Sendable`: every mutable property is read and written under `lock`, and nothing calls out while holding it.
final class HostLoadMonitor: @unchecked Sendable {
    struct Reading {
        let conditions: HostLoadPolicy.Conditions
        let streaming: Bool
        /// The rate the phone asked for; nil until it has.
        let requestedFramesPerSecond: Int?
        let timings: EncodeTimings.Summary?
    }

    private let lock = NSLock()
    private var governor = EncodeLoadGovernor()
    private var conditionsCap: Int?
    private var activity: NSObjectProtocol?
    private var lastSlowLog = ContinuousClock.Instant.now - .seconds(60)

    /// The limit now in force, nil for none.
    var framesPerSecondCap: Int? {
        lock.withLock { HostLoadPolicy.tighter(conditionsCap, governor.framesPerSecondCap) }
    }

    /// Returns the new limit when it changed (a nil inside means the limit was lifted), and whether the encode time deserves a log line.
    func observe(_ reading: Reading) -> (change: Int??, slowEncodeLine: String?) {
        let (change, released) = lock.withLock { () -> (Int??, NSObjectProtocol?) in
            let before = HostLoadPolicy.tighter(conditionsCap, governor.framesPerSecondCap)
            conditionsCap = HostLoadPolicy.framesPerSecondCap(reading.conditions)
            if !reading.streaming {
                governor = EncodeLoadGovernor()
            } else if let timings = reading.timings {
                let rate = HostLoadPolicy.tighter(reading.requestedFramesPerSecond ?? 60, before) ?? 60
                _ = governor.observe(averageEncodeMilliseconds: timings.averageMilliseconds, framesPerSecond: rate)
            }
            let after = HostLoadPolicy.tighter(conditionsCap, governor.framesPerSecondCap)

            // Held only while a phone is watching: macOS then keeps this app's threads out of App Nap and timer coalescing, which is what delays a frame on a Mac with other work to do. Idle system sleep stays allowed.
            var released: NSObjectProtocol?
            if reading.streaming, activity == nil {
                activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical], reason: "Streaming the screen to a phone")
            } else if !reading.streaming {
                released = activity
                activity = nil
            }
            return (after == before ? nil : .some(after), released)
        }
        if let released { ProcessInfo.processInfo.endActivity(released) }
        return (change, slowLine(reading))
    }

    /// Only when a frame took over half its time, and at most every ten seconds, so a busy Mac explains itself without filling the log.
    private func slowLine(_ reading: Reading) -> String? {
        guard reading.streaming, let timings = reading.timings else { return nil }
        let rate = reading.requestedFramesPerSecond ?? 60
        guard timings.averageMilliseconds >= EncodeLoadGovernor.budgetMilliseconds(framesPerSecond: rate) / 2 || timings.maximumMilliseconds >= 100 else { return nil }
        let now = ContinuousClock.now
        let due = lock.withLock { () -> Bool in
            guard now - lastSlowLog >= .seconds(10) else { return false }
            lastSlowLog = now
            return true
        }
        guard due else { return nil }
        return "encoding is slow · \(Int(timings.averageMilliseconds.rounded())) ms a frame on average, \(Int(timings.maximumMilliseconds.rounded())) ms at most, over \(timings.frames) frames at \(rate) fps"
    }
}
