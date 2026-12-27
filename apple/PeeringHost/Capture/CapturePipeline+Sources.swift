import CoreMedia
import CoreVideo
import Foundation
import PeeringKit
import RemoteCore
import ScreenCaptureKit
import os

extension CapturePipeline {
    /// Forgets the window list if a window moved, so the next lookup is current.
    func forgetWindowListIfStale() {
        guard case .capture(let resolver, _, _) = backend else { return }
        resolver.invalidateIfWindowsMoved()
    }

    func forgetWindowList() {
        guard case .capture(let resolver, _, _) = backend else { return }
        resolver.invalidate()
    }

    /// A captured source has gone while the phone's catalogue still lists it. See ``CaptureSourceResolver/invalidate()``.
    func noteSourceMayHaveGone() {
        guard case .capture(let resolver, _, _) = backend else { return }
        resolver.invalidate()
    }

    /// A source this pipeline built a stream for and got nothing out of; otherwise taps on it do nothing. See ``CaptureSourceResolver/markUncapturable(_:)``.
    func markUncapturable(_ source: CaptureSource) {
        guard case .capture(let resolver, _, _) = backend else { return }
        resolver.markUncapturable(source)
    }

    /// A tile that produced no picture although its window is open and listed. See ``CaptureSourceResolver/markUncapturable(_:)``.
    func noteTileUncapturable(_ index: Int) {
        guard case .capture(let resolver, _, let compositor) = backend,
              let source = compositor.source(forEngine: index)
        else { return }
        resolver.markUncapturable(source)
    }

    /// Asked before a switch stops anything. A synthetic pipeline takes any source; an arrangement is only known by building its plan.
    func capturability(of source: CaptureSource) async -> SourceCapturability {
        switch backend {
        case .synthetic: .capturable
        case .capture(let resolver, _, _): source.isMosaic ? .unknown : await resolver.capturability(of: source)
        }
    }

    /// Re-arranges a running mosaic's captures. Returns false rather than throwing when it cannot, sending the caller down ``stop()`` and the usual build. The encoder is always new, for the new canvas.
    func recompose(_ source: CaptureSource) async -> Bool {
        guard case .mosaic(let requested) = source,
              let layout = requested.validated, !layout.tiles.isEmpty,
              case .capture(let resolver, _, let compositor) = backend
        else { return false }
        // Parked counts: the held captures are what gets rearranged.
        let held = lock.withLock { (runningEngine as? MosaicCompositor, parkedMosaic) }
        guard held.0 === compositor || held.1 === compositor else { return false }

        guard let catalog = try? await resolver.catalog() else { return false }
        let plan = MosaicPlan.make(layout: layout, catalog: catalog, resolver: resolver)
        guard !plan.tiles.isEmpty, compositor.canReuseCaptures(for: plan) else { return false }

        guard let encoder = try? VideoEncoder(
            codec: codec,
            pixelSize: plan.canvas,
            frameRate: plan.frameRate
        ) else { return false }

        // The window's engine stops before the canvas returns: alternating canvas and window frames into one encoder rebuilds it every frame.
        let departing = lock.withLock { runningEngine }
        if let departing, (departing as? MosaicCompositor) !== compositor {
            await departing.stop()
        }

        do {
            try await compositor.replan(plan)
        } catch {
            CaptureHostHooks.reportFailure(error)
            pipelineLog.error("""
                a mosaic could not be rearranged, so it is being rebuilt: \
                \(String(describing: error), privacy: .public)
                """)
            return false
        }

        // Read before the attach and shut down after, so nothing hands a frame to a dead session.
        let previousEncoder = lock.withLock { self.encoder }
        attach(engine: compositor, encoder: encoder, source: source)
        previousEncoder?.shutdown()
        lock.withLock { parkedMosaic = nil }
        encoder.requestKeyframe()
        return true
    }

    func stop() async {
        await releaseRunningSource(keepingMosaicFor: nil)
    }

    /// Keeps (parks) an arrangement's captures when the next source is one of its windows. Anything else stops them, or they would capture for the rest of the process.
    func releaseRunningSource(keepingMosaicFor next: CaptureSource?) async {
        // Read before the stop: the engine that is not running must not be stopped in its place.
        let running = lock.withLock { runningEngine } ?? engine
        var kept: MosaicCompositor?
        if let next, let compositor = running as? MosaicCompositor, compositor.holdsTile(next) {
            kept = compositor
            await compositor.park()
        } else {
            await running.stop()
        }

        let abandoned = lock.withLock { () -> MosaicCompositor? in
            let previous = parkedMosaic
            parkedMosaic = kept
            return previous === kept ? nil : previous
        }
        await abandoned?.stop()

        let encoder = lock.withLock { () -> VideoEncoder? in
            let current = self.encoder
            self.encoder = nil
            self.source = nil
            self.awaitsKeyframe = false
            self.runningEngine = nil
            return current
        }
        idleRefresh.cancel()
        encoder?.shutdown()
    }

    func takeEncodeTimings() -> EncodeTimings.Summary? {
        lock.withLock { encoder }?.takeTimings()
    }

    /// Forces the next frame to be a keyframe without waiting for the interval or tearing the session down.
    func requestKeyframe() {
        let decision = lock.withLock { () -> KeyframeThrottle.Decision in
            awaitsKeyframe = true
            keyframeWait.asked(at: .now)
            return keyframeThrottle.decide(at: .now)
        }
        switch decision {
        case .now:
            askEncoderForKeyframe()
        case .wait(let remaining):
            Task { [weak self] in
                try? await Task.sleep(for: remaining)
                self?.lock.withLock { self?.keyframeThrottle.releaseHeld(at: .now) }
                self?.askEncoderForKeyframe()
            }
        case .covered:
            break
        }
        Task { [weak self] in
            try? await Task.sleep(for: KeyframeWait.nudgeAfter)
            self?.nudgeIfStillWaiting()
        }
    }

    private func askEncoderForKeyframe() {
        let (encoder, source) = lock.withLock { (self.encoder, self.source) }
        if let encoder {
            encoder.requestKeyframe()
        } else {
            CaptureHostHooks.reportKeyframe(.noEncoder, source: source)
        }
    }

    /// A still screen sends no frame to carry the keyframe, so the client joining it saw nothing until something moved. Asking the stream to redraw gives the request a real frame to ride on.
    private func nudgeIfStillWaiting() {
        let engine = lock.withLock { () -> CaptureEngine? in
            guard awaitsKeyframe, let source, !source.isMosaic, keyframeWait.shouldNudge(at: .now) else { return nil }
            return runningEngine as? CaptureEngine
        }
        guard let engine else { return }
        // Asking the stream to redraw took 1.5 s after a desktop switch, freezing every phone meanwhile. The held picture is current and encodes now.
        let source = heldSource
        if idleRefresh.repeatNow() {
            pipelineLog.notice("no frame yet for the requested keyframe; encoding the held picture")
            CaptureHostHooks.reportKeyframe(.encodedHeldPicture, source: source)
            return
        }
        pipelineLog.notice("no frame yet for the requested keyframe; asking the capture for a fresh one")
        CaptureHostHooks.reportKeyframe(.askedStreamRedraw, source: source)
        engine.refreshFrame()
    }

    func setBitrate(_ bitsPerSecond: Int) {
        let (encoder, forcesKeyframe) = lock.withLock { (self.encoder, bitrateKeyframes.change(to: bitsPerSecond, now: .now)) }
        encoder?.setBitrate(bitsPerSecond)
        if forcesKeyframe { encoder?.requestKeyframe() }
    }
}
