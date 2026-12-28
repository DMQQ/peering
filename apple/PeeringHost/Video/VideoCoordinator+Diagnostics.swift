import Foundation
import PeeringKit
import RemoteCore
import os

/// What the coordinator hands its ``CaptureDiagnostics``: readings of its own state, taken under its own lock.
extension VideoCoordinator {
    func startHeartbeat() {
        diagnostics.startHeartbeat(from: diagnosticReading()) { [weak self] in self?.diagnosticReading() }
    }

    func reportClientChange(_ change: HostVideoEvent.ClientChange) {
        let audience = lock.withLock { HostVideoEvent.AudienceFacts(self.audience) }
        HostTelemetry.video(.videoClient(change: change, audience: audience))
    }

    /// One line for every source a phone asked for, in the phone's own words for it (`source asked: <id>`), so a tap that changed nothing can be followed from one log into the other.
    func reportSourceRequest(_ source: CaptureSource, outcome: HostVideoEvent.SwitchOutcome) {
        let asker = HostSessionFacts.shared.soleSessionRef.map { "session \($0)" } ?? "an untagged session"
        coordinatorLog.notice("source asked: \(source.stableID, privacy: .public) by \(asker, privacy: .public), \(outcome.logText, privacy: .public)")
        HostTelemetry.video(.sourceRequested(source: HostVideoEvent.SourceFacts(source), outcome: outcome))
    }

    /// Read in two steps so no lock is held while the pipeline and streamer take theirs.
    private func diagnosticReading() -> CaptureDiagnostics.Reading {
        let (watched, transport) = lock.withLock { (!audience.isIdle, rate.transport) }
        return CaptureDiagnostics.Reading(health: healthSample(), watched: watched, transport: transport, source: pipeline.heldSource)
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

private extension HostVideoEvent.SwitchOutcome {
    var logText: String {
        switch self {
        case .started: "capture started"
        case .alreadyCapturing: "already being captured, so a keyframe was asked for"
        case .noAudience: "ignored, no phone is watching"
        case .failed: "failed"
        }
    }
}
