import Foundation
import PeeringKit
import RemoteCore

/// What the coordinator hands its ``CaptureDiagnostics``: readings of its own state, taken under its own lock.
extension VideoCoordinator {
    func startHeartbeat() {
        diagnostics.startHeartbeat(from: diagnosticReading()) { [weak self] in self?.diagnosticReading() }
    }

    func reportClientChange(_ change: HostVideoEvent.ClientChange) {
        let audience = lock.withLock { HostVideoEvent.AudienceFacts(self.audience) }
        HostTelemetry.video(.videoClient(change: change, audience: audience))
    }

    func reportSourceRequest(_ source: CaptureSource, outcome: HostVideoEvent.SwitchOutcome) {
        HostTelemetry.video(.sourceRequested(source: HostVideoEvent.SourceFacts(source), outcome: outcome))
    }

    /// Read in two steps so no lock is held while the pipeline and streamer take theirs.
    private func diagnosticReading() -> CaptureDiagnostics.Reading {
        let (watched, transport) = lock.withLock { (!audience.isIdle, videoTransport) }
        return CaptureDiagnostics.Reading(health: healthSample(), watched: watched, transport: transport, source: pipeline.currentSource)
    }

    private func healthSample() -> HostVideoHealth {
        let capture = statistics
        let stream = streamStatistics
        return HostVideoHealth(
            framesDelivered: capture.framesDelivered, idleSamples: capture.idleSamples, framesEncoded: capture.framesEncoded,
            encoderDropped: capture.framesDropped, framesSent: stream.sent, sendDropped: stream.dropped,
            droppedAwaitingKeyframe: stream.droppedAwaitingKeyframe, keyframesSent: stream.keyframesSent, bytesSent: stream.bytesSent
        )
    }
}
