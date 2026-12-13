import Foundation
import PeeringKit
import RemoteCore
import os

/// The coordinator's stateful diagnostics: the capture's start and first frame, and a heartbeat while someone watches. The coordinator reports what happened; ``CaptureTimeline`` decides what is worth sending.
final class CaptureDiagnostics: Sendable {
    /// What a heartbeat reads from the coordinator.
    struct Reading: Sendable {
        var health: HostVideoHealth
        var watched: Bool
        var transport: VideoTransport
        var source: CaptureSource?
    }

    static let heartbeatInterval = Duration.seconds(60)

    private let timeline = OSAllocatedUnfairLock(initialState: CaptureTimeline())

    func captureStarted(_ source: CaptureSource, trigger: HostVideoEvent.Trigger, begun: ContinuousClock.Instant, format: HostVideoEvent.CaptureFormat) {
        let now = ContinuousClock.now
        timeline.withLock { $0.captureStarted(source, at: now) }
        HostTelemetry.video(.captureStarted(
            source: HostVideoEvent.SourceFacts(source), trigger: trigger, startMilliseconds: (now - begun).wholeMilliseconds, format: format
        ))
    }

    /// Once per frame on VideoToolbox's thread: one unfair lock, and `idleSamples` is read only for the capture's first frame.
    func frameDelivered(from source: CaptureSource, idleSamples: () -> Int) {
        let now = ContinuousClock.now
        guard let wait = timeline.withLock({ $0.firstFrame(from: source, at: now) }) else { return }
        HostTelemetry.video(.captureFirstFrame(source: HostVideoEvent.SourceFacts(source), milliseconds: wait.wholeMilliseconds, idleSamples: idleSamples()))
    }

    /// Starts the heartbeat unless one runs. `read` answers nil once the coordinator is gone, which ends it.
    func startHeartbeat(from first: Reading, read: @escaping @Sendable () -> Reading?) {
        let began = timeline.withLock { $0.beginWatching(first.health, at: .now) }
        guard began else { return }
        Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.heartbeatInterval)
                guard let self, let reading = read(), self.beat(reading) else { return }
            }
        }
    }

    /// False once nobody watches, which ends the heartbeat.
    private func beat(_ reading: Reading) -> Bool {
        let interval = timeline.withLock { $0.heartbeat(reading.health, at: .now, watched: reading.watched) }
        guard let interval else { return false }
        HostTelemetry.video(.health(source: reading.source.map(HostVideoEvent.SourceFacts.init), interval: interval, transport: reading.transport))
        return true
    }
}
