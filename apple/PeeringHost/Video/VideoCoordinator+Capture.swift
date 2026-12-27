import AVFoundation
import CoreGraphics
import CoreMedia
import Foundation
import PeeringKit
import RemoteCore
import os

extension VideoCoordinator {
    /// The built-in display when there is one, else the main: the first connect showed the external screen and the phone then moved itself to the built-in one, so the picture changed with nobody asking.
    static var defaultSource: CaptureSource {
        .display(UInt32(builtInDisplayID() ?? CGMainDisplayID()))
    }

    private static func builtInDisplayID() -> CGDirectDisplayID? {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return nil }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return nil }
        return ids.first { CGDisplayIsBuiltin($0) != 0 }
    }

    func ensureCapturing() async throws {
        let formatMatches = pipeline.codec == desiredCodec()
        var (target, asked) = lock.withLock { (capture.attachTarget(default: Self.defaultSource), capture.hasChoice) }
        guard startDecision(for: target, formatMatches: formatMatches, site: .attach).startsCapture || forgetIfSilent(target) else {
            coordinatorLog.notice("attach · \(target.description, privacy: .public) is already being captured, so nothing is started")
            return
        }
        switch await switchDecision(for: target) {
        case .switchNow:
            break
        case .refuse(let standIn), .fallBack(let standIn):
            // A resume source that has gone. What is running stays, unless this client needs another format.
            target = standIn
            asked = false
            guard startDecision(for: target, formatMatches: formatMatches, site: .attach).startsCapture else { return }
        }
        coordinatorLog.notice("attach · starting \(target.description, privacy: .public), \(asked ? "the source the client asked for" : "this Mac's choice", privacy: .public)")
        try await startCapture(target, trigger: .attach)
    }

    /// A stream can die without saying so and stay recorded as live, and an attach that believed it asked for a keyframe that never came. Forgetting it here makes this attach start it again, once.
    private func forgetIfSilent(_ source: CaptureSource) -> Bool {
        guard let quietFor = pipeline.quietFor, SilentCapture.isSilent(quietFor: quietFor) else { return false }
        coordinatorLog.error("""
            capture of \(source.description, privacy: .public) is recorded as running but has handed over nothing for \
            \(quietFor.wholeMilliseconds, privacy: .public) ms; starting it again
            """)
        reportNoFrames(source, verdict: .failed, stats: statistics)
        lock.withLock { capture.lost() }
        return true
    }

    func switchSource(_ source: CaptureSource) async throws {
        let operation = lock.withLock { () -> Task<Void, Error> in
            // Recorded before the switch, under the same lock, so a disconnect's stop cannot race the start.
            capture.choose(source)
            let previous = lifecycleTail
            let operation = Task { [weak self] in
                if let previous { await previous.value }
                guard let self else { return }
                try await self.applySwitch(to: source)
            }
            lifecycleTail = Task { _ = await operation.result }
            return operation
        }

        do {
            try await operation.value
        } catch {
            reportSourceRequest(source, outcome: .failed)
            throw error
        }
    }

    /// On the lifecycle queue. The source already being captured gets a fresh keyframe rather than a rebuild.
    private func applySwitch(to source: CaptureSource) async throws {
        guard lock.withLock({ !audience.isIdle }) else {
            reportSourceRequest(source, outcome: .noAudience)
            return
        }
        guard startDecision(for: source, formatMatches: true, site: .sourceSwitch).startsCapture else {
            reportSourceRequest(source, outcome: .alreadyCapturing)
            pipeline.requestKeyframe()
            onSourceChanged?(source)
            return
        }
        switch await switchDecision(for: source) {
        case .switchNow:
            try await startCapture(source, trigger: .sourceSwitch)
            reportSourceRequest(source, outcome: .started)
        case .refuse:
            throw CaptureError.sourceNoLongerAvailable
        case .fallBack(let replacement):
            try await startCapture(replacement, trigger: .fallback)
            pipeline.requestKeyframe()
            throw CaptureError.sourceNoLongerAvailable
        }
    }

    /// Compares the live source with what the pipeline holds. Finding the record stale is reported, since it once left phones waiting for a picture that never came.
    private func startDecision(for target: CaptureSource, formatMatches: Bool, site: HostVideoEvent.WedgeSite) -> CaptureStartDecision {
        let held = pipeline.heldSource
        let decision = lock.withLock { capture.startDecision(for: target, pipelineHolds: held, formatMatches: formatMatches) }
        if decision == .restartWedged {
            coordinatorLog.error("capture was recorded as live but the pipeline did not hold it; starting it again · \(site.rawValue, privacy: .public)")
            HostTelemetry.video(.captureWedged(source: HostVideoEvent.SourceFacts(target), site: site))
        }
        return decision
    }

    func startCapture(_ source: CaptureSource, trigger: CaptureTrigger) async throws {
        let begun = ContinuousClock.now
        // Read under one lock so a pair changed while queued is not split across two streams.
        let (resolution, frameRate) = lock.withLock { (captureResolution, captureFrameRate) }
        // Before the start, because the description it holds belongs to the source being replaced:
        adapter.forget()
        pipeline.useCodec(desiredCodec())
        do {
            try await pipeline.start(
                source: source,
                frameRate: frameRate.rawValue,
                resolution: resolution,
                budgetKbps: resolutionBudgetKbps
            )
        } catch {
            await startFailed(source, trigger: trigger, error: error)
            throw error
        }
        let format = HostVideoEvent.CaptureFormat(resolution: resolution.rawValue, frameRate: frameRate.rawValue, codec: pipeline.codec.rawValue)
        diagnostics.captureStarted(source, trigger: trigger, begun: begun, format: format)
        lock.withLock { capture.started(source) }
        onSourceChanged?(source)
        armWatchdog(source: source)
        onStatus?("Capturing \(source.description)")
        coordinatorLog.notice("""
            capture started · \(source.description, privacy: .public) at \
            \(resolution.rawValue, privacy: .public) size \
            @ \(frameRate.rawValue, privacy: .public) fps
            """)
    }

    /// Keeps the record true to the pipeline, and puts a picture back when the failed start took the previous one down.
    private func startFailed(_ source: CaptureSource, trigger: CaptureTrigger, error: Error) async {
        let pipelineHoldsSource = pipeline.holdsSource
        HostTelemetry.video(.captureFailed(
            source: HostVideoEvent.SourceFacts(source), trigger: trigger,
            failure: HostVideoEvent.FailureFacts(error), pipelineEmpty: !pipelineHoldsSource
        ))
        var sourceGone = false
        if case .sourceUnavailable? = error as? CaptureError { sourceGone = true }
        let replacement = lock.withLock {
            capture.startFailed(
                source, trigger: trigger, pipelineHoldsSource: pipelineHoldsSource, sourceGone: sourceGone, default: Self.defaultSource
            )
        }
        if !pipelineHoldsSource { onSourceChanged?(nil) }
        guard let replacement else { return }
        coordinatorLog.notice("""
            capture of \(source.description, privacy: .public) failed; \
            showing \(replacement.description, privacy: .public) instead
            """)
        do {
            try await startCapture(replacement, trigger: .fallback)
            pipeline.requestKeyframe()
        } catch {
            coordinatorLog.error("fallback capture failed too: \(String(describing: error), privacy: .public)")
        }
    }

    func armWatchdog(source: CaptureSource) {
        let item = DispatchWorkItem { [weak self] in
            self?.reportNoFrames(source: source)
        }
        let previous = lock.withLock { () -> DispatchWorkItem? in
            let old = watchdog
            watchdog = item
            return old
        }
        previous?.cancel()
        DispatchQueue.global(qos: .utility).asyncAfter(
            deadline: .now() + Self.firstFrameGrace,
            execute: item
        )
    }

    func cancelWatchdog() {
        let item = lock.withLock { () -> DispatchWorkItem? in
            let current = watchdog
            watchdog = nil
            return current
        }
        item?.cancel()
    }

    private func reportNoFrames(_ source: CaptureSource, verdict: HostVideoEvent.NoFramesVerdict, stats: CapturePipeline.Statistics) {
        HostTelemetry.video(.captureNoFrames(
            source: HostVideoEvent.SourceFacts(source), verdict: verdict, framesDelivered: stats.framesDelivered, idleSamples: stats.idleSamples
        ))
    }

    func reportNoFrames(source: CaptureSource) {
        let stats = statistics
        let permission = CGPreflightScreenCaptureAccess()
        coordinatorLog.error("""
            capture produced no frames in \(Int(Self.firstFrameGrace), privacy: .public)s · \
            source \(source.description, privacy: .public) · \
            screen recording \(permission ? "granted" : "NOT granted", privacy: .public) · \
            stream delivered \(stats.framesDelivered, privacy: .public), \
            idle \(stats.idleSamples, privacy: .public)
            """)

        // Pictureless frames mean a working stream over a still screen, hence ``CaptureEngine`` counts both.
        if stats.idleSamples > 0 && stats.framesDelivered == 0 {
            reportNoFrames(source, verdict: .stillScreen, stats: stats)
            onStatus?("Capturing \(source.description) · nothing new to send yet")
            return
        }

        guard permission else {
            reportNoFrames(source, verdict: .permissionDenied, stats: stats)
            onFailure?(.screenRecordingDenied)
            return
        }
        reportNoFrames(source, verdict: .failed, stats: stats)

            // Keep the window listed: minimised, hidden and off-Space windows also produce nothing.

        onFailure?(.streamFailed(
            "Capture started but produced no frames from \(source.description), and Screen "
                + "Recording permission is granted. The source may have gone away."
        ))
    }
}

extension VideoCoordinator {
    func setDeclaredVideoCodecs(_ codecs: [String]?, clientKey: Data?) {
        guard let clientKey else { return }
        lock.withLock { declaredVideoCodecs[clientKey] = codecs }
    }

    /// The host's own codec, unless the client being served said it cannot decode it.
    func desiredCodec() -> VideoCodec {
        let declared = lock.withLock { audience.served?.peerPublicKey.flatMap { declaredVideoCodecs[$0] } }
        let chosen = RemoteCore.VideoCodec.negotiated(preferred: pipeline.preferredCodec.wireCodec, declared: declared)
        return chosen == .hevc ? .hevc : .h264
    }
}
