import Foundation
import RemoteCore

/// When the running capture started and whether its first frame has come, plus the baseline of the heartbeat while someone watches. Callers report what happened and get back what to send; none of them steps this state themselves.
public struct CaptureTimeline: Sendable {
    private var started: (source: CaptureSource, at: ContinuousClock.Instant)?
    private var firstFrameSeen = false
    private var healthBaseline: (sample: HostVideoHealth, at: ContinuousClock.Instant)?

    public init() {}

    public var isWatching: Bool { healthBaseline != nil }

    public mutating func captureStarted(_ source: CaptureSource, at now: ContinuousClock.Instant) {
        started = (source, now)
        firstFrameSeen = false
    }

    /// How long the running capture took to produce its first frame, once per capture. A frame from any other source (one still draining from the capture before) answers nil.
    public mutating func firstFrame(from source: CaptureSource, at now: ContinuousClock.Instant) -> Duration? {
        guard !firstFrameSeen, let started, started.source == source else { return nil }
        firstFrameSeen = true
        return now - started.at
    }

    /// Starts the heartbeat's baseline. False when one is already running, so the caller does not start a second.
    public mutating func beginWatching(_ sample: HostVideoHealth, at now: ContinuousClock.Instant) -> Bool {
        guard healthBaseline == nil else { return false }
        healthBaseline = (sample, now)
        return true
    }

    /// One heartbeat: the interval since the last one, or nil once nobody is watching, which also ends the heartbeat.
    public mutating func heartbeat(_ sample: HostVideoHealth, at now: ContinuousClock.Instant, watched: Bool) -> HostVideoHealth.Interval? {
        guard watched, let baseline = healthBaseline else {
            healthBaseline = nil
            return nil
        }
        healthBaseline = (sample, now)
        return sample.interval(since: baseline.sample, over: now - baseline.at)
    }
}
