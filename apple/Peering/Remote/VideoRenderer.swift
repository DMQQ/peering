import AVFoundation
import AVKit
import CoreMedia
import CoreVideo
import Foundation
import PeeringKit
import Observation
import RemoteCore
import SwiftUI
import VideoToolbox
import os

// `nonisolated`: default isolation applies to file-scope globals too, and the renderer's queue could not read it.
nonisolated let videoLog = Logger(subsystem: "pl.dmq.peering", category: "video")

/// Decodes and displays the host's video stream. No `VTDecompressionSession`: `AVSampleBufferDisplayLayer` already owns a hardware decoder fed compressed samples, so a second one would only add memory and latency.
/// `nonisolated` on purpose: the app's MainActor default would put 60 Hz enqueueing on the thread that lays out SwiftUI and drop frames. Everything runs on ``queue``.
nonisolated final class VideoRenderer: @unchecked Sendable {
    let queue = DispatchQueue(label: "pl.dmq.peering.video", qos: .userInteractive)
    let lock = NSLock()

    var renderer: AVSampleBufferVideoRenderer?
    var formatDescription: CMVideoFormatDescription?
    /// A forced recovery point can beat SwiftUI to creating the display layer on a fast reconnect; kept until ``attach(_:)`` since it is the only frame a decoder can start from on a still desktop.
    var deferredKeyframe = DeferredVideoKeyframe()
    var snapshot = Snapshot()
    /// Whether the next frame to the live layer is the first of the config just applied, which ``onFirstFrame`` reports.
    private var awaitingFirstFrameOfConfig = false
    /// Frames enqueued since the stream's description last changed, so a decode failure says how far in it came.
    private var framesSinceConfig = 0
    /// Across every stream this renderer has shown, so a session reads its own count as a difference. Guarded by `lock`.
    private var _decodeFailures = 0
    var decodeFailures: Int { lock.withLock { _decodeFailures } }
    private static let startupFramesLogged = 5
    /// Milliseconds of uptime when the current wait for a keyframe began; queue-confined.
    private var waitingSince: Double?

    private func noteWaiting(_ reason: String) {
        guard waitingSince == nil else { return }
        waitingSince = ProcessInfo.processInfo.systemUptime * 1000
        videoLog.notice("waiting for a keyframe: \(reason, privacy: .public)")
    }

    /// Queue-confined; removed when the renderer is replaced or detached.
    var failureObserver: NSObjectProtocol?

    /// Queue-confined, like the keyframe policy: whether a look at the keyframe wait is already scheduled.
    private var keyframeRecheckScheduled = false

    /// Called on the main actor when the first frame of the last applied config reaches the live layer. A config arrives before its own picture (keyframe encode plus network), and until then the layer still shows the old stream.
    private var _onFirstFrame: (@MainActor @Sendable () -> Void)?
    var _framesBelongTo: String?

    private var keyframeRequests = KeyframeRequestPolicy()
    private var _onNeedsKeyframe: (@MainActor @Sendable () -> Void)?

    /// Called on the main actor when frames keep being dropped for want of a keyframe, so the session can ask the host for one.
    var onNeedsKeyframe: (@MainActor @Sendable () -> Void)? {
        get { lock.withLock { _onNeedsKeyframe } }
        set { lock.withLock { _onNeedsKeyframe = newValue } }
    }

    var onFirstFrame: (@MainActor @Sendable () -> Void)? {
        get { lock.withLock { _onFirstFrame } }
        set { lock.withLock { _onFirstFrame = newValue } }
    }

    var lastEnqueued: CMSampleBuffer?
    /// The most recent frame a decoder could start from, kept for the trip back from the background, which loses the layer's contents and the decode queue. See ``repaintAfterForegrounding()``.
    var lastKeyframeSample: CMSampleBuffer?

    // MARK: - The frozen layer

    /// Read from the main thread, unlike everything else here (confined to ``queue``): a freeze must read the frame at the instant of the tap, and a queue hop lets the animation start against the previous snapshot.
    var liveRenderer: AVSampleBufferVideoRenderer?

    /// An image, not a run of frames: a separate decoder fed keyframe-to-now samples rewound through the run, showed stale pictures and mixed formats. The layer is asked for the frame it is showing instead. See ``displayedPicture()``.
    var _stillPicture: CGImage?
    var _mosaicSnapshot: CGImage?

    // MARK: - Attachment

    /// `AVSampleBufferDisplayLayer` is not Sendable; it is marked as a transfer here, its only thread crossing, because `sampleBufferRenderer` is safe to enqueue into from a background thread.
    @MainActor
    func attach(_ layer: AVSampleBufferDisplayLayer) {
        // The renderer, not the layer: the layer's own `enqueue`/`flush` are deprecated. Read on the main actor since the property is main-actor isolated.
        nonisolated(unsafe) let renderer = layer.sampleBufferRenderer
        queue.async { [weak self] in
            guard let self else { return }
            self.renderer = renderer
            self.lock.withLock { self.liveRenderer = renderer }
            self.observeFailures(of: renderer)
            guard let replay = self.deferredKeyframe.take(), let format = self.formatDescription else {
                self.repaintNewLayer(renderer)
                return
            }
            self.enqueue(replay.frame, on: renderer, format: format)
            guard replay.missedLaterFrames else { return }
            // The keyframe is shown, but the deltas that followed it are gone, so the next ones must wait for a fresh keyframe.
            self.lock.withLock { self.snapshot.awaitingKeyframe = true }
            let ask = self.lock.withLock { self._onNeedsKeyframe }
            Task { @MainActor in ask?() }
        }
    }

    /// A failed layer draws the system's yellow warning triangle over black, and recovery in ``enqueue(_:on:format:)`` only runs when another frame arrives, which a still Mac never sends. So the failure itself triggers the flush and the ask for a keyframe.
    private func observeFailures(of renderer: AVSampleBufferVideoRenderer) {
        if let failureObserver { NotificationCenter.default.removeObserver(failureObserver) }
        failureObserver = NotificationCenter.default.addObserver(
            forName: AVSampleBufferVideoRenderer.didFailToDecodeNotification, object: renderer, queue: nil
        ) { [weak self, weak renderer] _ in
            guard let self, let renderer else { return }
            self.queue.async {
                guard self.renderer === renderer else { return }
                let error = renderer.error as NSError?
                videoLog.notice("renderer failed to decode at frame \(self.framesSinceConfig, privacy: .public) of this stream; flushing and asking for a keyframe · \(error.map { "\($0.domain) \($0.code)" } ?? "no error", privacy: .public)")
                renderer.flush()
                self.lock.withLock {
                    self._decodeFailures += 1
                    self.snapshot.awaitingKeyframe = true
                    self.snapshot.lastError = renderer.error?.localizedDescription
                }
                self.askForKeyframeIfDue()
            }
        }
    }

    /// A layer attached while a stream is already running starts empty, and a Mac with a still screen sends nothing until something moves, so it would stay black. It is given the last keyframe at once, and a fresh keyframe is asked for because the deltas since are not in it. Queue-confined.
    private func repaintNewLayer(_ renderer: AVSampleBufferVideoRenderer) {
        let (keyframe, streamIsLive) = lock.withLock {
            (lastKeyframeSample, snapshot.readyGeneration == snapshot.configGeneration)
        }
        guard let keyframe,
              VideoLayerReattach.action(hasKeyframe: true, streamIsLive: streamIsLive) == .showKeyframeAndAskForFresh
        else { return }
        renderer.enqueue(keyframe)
        let ask = lock.withLock {
            snapshot.awaitingKeyframe = true
            return _onNeedsKeyframe
        }
        Task { @MainActor in ask?() }
    }

    // MARK: - Stream lifecycle

    /// H.264 parameter sets are out of band, so a decoder keeping the old format description after a source switch decodes garbage.
    func configure(_ config: VideoStreamConfig) {
        queue.async { [weak self] in
            guard let self else { return }

            guard let format = Self.makeFormatDescription(config) else {
                videoLog.error("rejected a \(config.codec.rawValue, privacy: .public) stream config: the parameter sets did not form a format description")
                // Cleared rather than left on the previous stream's description, which wrapped new frames in old parameter sets. `enqueue` drops everything while `formatDescription` is nil, so the client shows black and `lastError` says why.
                self.renderer?.flush()
                self.formatDescription = nil
                self.lock.withLock {
                    self.snapshot.hasConfig = false
                    self.snapshot.awaitingKeyframe = true
                    self.snapshot.lastError = "Unusable parameter sets for \(config.codec.rawValue)"
                }
                return
            }

            self.formatDescription = format
            self.deferredKeyframe.reset()
            // The queue is discarded: old pictures are in the old format and would render against a replaced SPS.
            self.lock.withLock { self._framesBelongTo = config.sourceID }
            self.renderer?.flush(removingDisplayedImage: false)
            self.awaitingFirstFrameOfConfig = true

            self.lock.withLock {
                let generation = self.snapshot.configGeneration + 1
                self.snapshot = Snapshot()
                self.snapshot.configGeneration = generation
                self.snapshot.hasConfig = true
                self.snapshot.pixelWidth = config.pixelWidth
                self.snapshot.pixelHeight = config.pixelHeight
                self.snapshot.codec = config.codec
                self.snapshot.awaitingKeyframe = true
                self.snapshot.lastError = nil
            }
            videoLog.notice("stream configured: \(config.sourceID, privacy: .public) \(config.codec.rawValue, privacy: .public) \(config.pixelWidth)x\(config.pixelHeight) with \(config.parameterSets.count) parameter set(s)")
        }
    }

    /// Submits one compressed picture.
    func enqueue(_ frame: EncodedVideoFrame) {
        queue.async { [weak self] in
            guard let self, let format = self.formatDescription else { return }
            guard let renderer = self.renderer else {
                self.deferredKeyframe.record(frame)
                return
            }
            self.enqueue(frame, on: renderer, format: format)
        }
    }

    /// Queue-confined, like ``keyframeRequests``.
    private func askForKeyframeIfDue() {
        scheduleKeyframeRecheck()
        guard keyframeRequests.noteDrop(at: ProcessInfo.processInfo.systemUptime) else { return }
        videoLog.notice("asking the Mac for a keyframe")
        let ask = lock.withLock { _onNeedsKeyframe }
        Task { @MainActor in ask?() }
    }

    /// The ask is otherwise made only when another frame is dropped, and a screen that has gone still after a desktop slide sends none: the picture waited for a keyframe nobody asked for until something on the Mac moved. This looks again while the wait lasts.
    private func scheduleKeyframeRecheck() {
        guard !keyframeRecheckScheduled else { return }
        keyframeRecheckScheduled = true
        queue.asyncAfter(deadline: .now() + .milliseconds(350)) { [weak self] in
            guard let self else { return }
            self.keyframeRecheckScheduled = false
            guard self.lock.withLock({ self.snapshot.awaitingKeyframe }) else { return }
            self.askForKeyframeIfDue()
        }
    }

    /// Queue-confined half of ``enqueue(_:)``, also replays a keyframe that arrived before the display surface existed.
    private func enqueue(
        _ frame: EncodedVideoFrame,
        on renderer: AVSampleBufferVideoRenderer,
        format: CMVideoFormatDescription
    ) {
        // A failed renderer is sticky: without a flush the layer refuses every later frame.
        // This runs before the keyframe gate on purpose: the flush invalidates the stream like a new config, so it must re-arm the gate and then be judged by it. In the other order an inter frame passed the gate, hit a just-emptied renderer, and the stream stayed broken.
        if renderer.status == .failed {
            videoLog.notice("renderer failed; flushing and waiting for a keyframe · \(renderer.error?.localizedDescription ?? "no error", privacy: .public)")
            renderer.flush()
            self.lock.withLock {
                self.snapshot.awaitingKeyframe = true
                self.snapshot.lastError = renderer.error?.localizedDescription
            }
        }

        // No keyframe yet means nothing to decode against: an inter frame here gives a decode error and a flush that costs frames that would have worked.
        let awaitingKeyframe = self.lock.withLock { self.snapshot.awaitingKeyframe }
        switch VideoFrameGate.admit(isKeyframe: frame.isKeyframe, awaitingKeyframe: awaitingKeyframe, rendererReady: renderer.isReadyForMoreMediaData) {
        case .drop:
            self.lock.withLock { self.snapshot.framesDropped += 1 }
            noteWaiting("dropped a delta while waiting for a keyframe")
            askForKeyframeIfDue()
            return
        case .dropAndAwaitKeyframe:
            noteWaiting("renderer not ready for a delta; now waiting for a keyframe")
            self.lock.withLock {
                self.snapshot.framesDropped += 1
                self.snapshot.awaitingKeyframe = true
            }
            askForKeyframeIfDue()
            return
        case .flushThenEnqueue:
            renderer.flush()
        case .enqueue:
            break
        }

        guard let sample = Self.makeSampleBuffer(frame, format: format) else {
            self.lock.withLock { self.snapshot.framesDropped += 1 }
            videoLog.error("makeSampleBuffer failed for a \(frame.isKeyframe ? "key" : "delta", privacy: .public) frame")
            return
        }

        // Enqueued straight onto the live layer: it is hidden behind the frozen one for a whole transition (see ``VideoHostView/stillView``), so an unsettled frame is never seen.
        renderer.enqueue(sample)
        let firstOfConfig = awaitingFirstFrameOfConfig
        if firstOfConfig {
            awaitingFirstFrameOfConfig = false
            framesSinceConfig = 0
        }
        framesSinceConfig += 1
        if framesSinceConfig <= Self.startupFramesLogged {
            videoLog.notice("startup frame \(self.framesSinceConfig, privacy: .public): \(frame.isKeyframe ? "key" : "delta", privacy: .public), \(frame.data.count, privacy: .public) B")
        }
        self.lock.withLock {
            self.lastEnqueued = sample
            if frame.isKeyframe { self.lastKeyframeSample = sample }
            self.snapshot.framesEnqueued += 1
            self.snapshot.bytesEnqueued += Int64(frame.data.count)
            self.snapshot.awaitingKeyframe = false
            self.snapshot.readyGeneration = self.snapshot.configGeneration
        }
        keyframeRequests.noteRecovered()
        if let since = waitingSince {
            waitingSince = nil
            videoLog.notice("picture recovered after \(Int(ProcessInfo.processInfo.systemUptime * 1000 - since)) ms with a \(frame.isKeyframe ? "key" : "delta", privacy: .public) frame")
        }
        if firstOfConfig {
            let landed = lock.withLock { _onFirstFrame }
            Task { @MainActor in landed?() }
        }
    }

    var currentSnapshot: Snapshot { lock.withLock { snapshot } }

    // MARK: - Format description

    // MARK: - Sample buffers
}
