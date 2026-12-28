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
/// `nonisolated` on purpose: the app's MainActor default would put 60 Hz enqueueing on the thread that lays out SwiftUI and drop frames.
/// `@unchecked Sendable`: every mutable property has one guard, named by the section it stands in. The decode path is confined to ``queue``; what another thread reads without waiting for a frame is under ``lock``, which is never held across a call out.
nonisolated final class VideoRenderer: @unchecked Sendable {
    let queue = DispatchQueue(label: "pl.dmq.peering.video", qos: .userInteractive)
    let lock = NSLock()

    // MARK: - Confined to `queue`

    // Touched only inside a block `configure`, `enqueue(_:)`, `attach`, `endStream`, `repaintAfterForegrounding`, the failure observer or the keyframe recheck puts on `queue`, and in the helpers only those blocks call. Nothing outside these files reads one.

    /// The layer pictures are enqueued on. Weak, like every reference to a layer here: it is the screen's, and a strong one kept a layer nobody could see alive and fed. Only a layer arriving or going away moves it, never a session ending. See ``VideoLayerAttachment``.
    weak var renderer: AVSampleBufferVideoRenderer?
    /// Every display layer that still exists, in the order they were mounted.
    var mountedLayers: [MountedLayer] = []
    var mountCount = 0
    var attachment = VideoLayerAttachment<Int>()
    var formatDescription: CMVideoFormatDescription?
    /// A forced recovery point can beat SwiftUI to creating the display layer on a fast reconnect; kept until ``attach(_:)`` since it is the only frame a decoder can start from on a still desktop.
    var deferredKeyframe = DeferredVideoKeyframe()
    /// Whether the next frame to the live layer is the first of the config just applied, which ``onFirstFrame`` reports.
    private var awaitingFirstFrameOfConfig = false
    /// Frames enqueued since the stream's description last changed, so a decode failure says how far in it came.
    var framesSinceConfig = 0
    /// Milliseconds of uptime when the current wait for a keyframe began.
    private var waitingSince: Double?
    /// Removed when the renderer is replaced or detached.
    var failureObserver: NSObjectProtocol?
    /// Whether a look at the keyframe wait is already scheduled.
    private var keyframeRecheckScheduled = false
    private var keyframeRequests = KeyframeRequestPolicy()

    // MARK: - Guarded by `lock`

    // Written on `queue` and by the main actor, read from either, always inside `lock.withLock`.

    var snapshot = Snapshot()
    /// Across every stream this renderer has shown, so a session reads its own count as a difference.
    var _decodeFailures = 0
    /// Called on the main actor when the first frame of the last applied config reaches the live layer. A config arrives before its own picture (keyframe encode plus network), and until then the layer still shows the old stream.
    private var _onFirstFrame: (@MainActor @Sendable () -> Void)?
    var _onNeedsKeyframe: (@MainActor @Sendable () -> Void)?
    var _framesBelongTo: String?
    var lastEnqueued: CMSampleBuffer?
    /// The most recent frame a decoder could start from, kept for the trip back from the background, which loses the layer's contents and the decode queue. See ``repaintAfterForegrounding()``.
    var lastKeyframeSample: CMSampleBuffer?
    /// The same layer as ``renderer``, kept a second time under the lock for the main thread: a freeze must read the frame at the instant of the tap, and a queue hop lets the animation start against the previous snapshot.
    weak var liveRenderer: AVSampleBufferVideoRenderer?
    /// An image, not a run of frames: a separate decoder fed keyframe-to-now samples rewound through the run, showed stale pictures and mixed formats. The layer is asked for the frame it is showing instead. See ``displayedPicture()``.
    var _stillPicture: CGImage?
    var _mosaicSnapshot: CGImage?

    var decodeFailures: Int { lock.withLock { _decodeFailures } }

    /// Called on the main actor when frames keep being dropped for want of a keyframe, so the session can ask the host for one.
    var onNeedsKeyframe: (@MainActor @Sendable () -> Void)? {
        get { lock.withLock { _onNeedsKeyframe } }
        set { lock.withLock { _onNeedsKeyframe = newValue } }
    }

    var onFirstFrame: (@MainActor @Sendable () -> Void)? {
        get { lock.withLock { _onFirstFrame } }
        set { lock.withLock { _onFirstFrame = newValue } }
    }

    private func noteWaiting(_ reason: String) {
        guard waitingSince == nil else { return }
        waitingSince = ProcessInfo.processInfo.systemUptime * 1000
        videoLog.notice("waiting for a keyframe: \(reason, privacy: .public)")
    }

    // MARK: - Stream lifecycle

    /// H.264 parameter sets are out of band, so a decoder keeping the old format description after a source switch decodes garbage.
    func configure(_ config: VideoStreamConfig) {
        queue.async { [weak self] in
            guard let self else { return }
            // Before the old stream's state goes: a layer taken up here is repainted from it.
            let renderer = self.displayRenderer()

            guard let format = Self.makeFormatDescription(config) else {
                videoLog.error("rejected a \(config.codec.rawValue, privacy: .public) stream config: the parameter sets did not form a format description")
                // Cleared rather than left on the previous stream's description, which wrapped new frames in old parameter sets. `enqueue` drops everything while `formatDescription` is nil, so the client shows black and `lastError` says why.
                renderer?.flush()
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
            self.attachment.streamConfigured()
            // The queue is discarded: old pictures are in the old format and would render against a replaced SPS.
            self.lock.withLock { self._framesBelongTo = config.sourceID }
            renderer?.flush(removingDisplayedImage: false)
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
            guard let self else { return }
            // Counted on arrival, not once drawn: a session whose pictures reached no layer read "Zero KB received" for two minutes, which hid that they were arriving at all.
            self.lock.withLock { self.snapshot.bytesReceived += Int64(frame.data.count) }
            guard let format = self.formatDescription else { return }
            let renderer = self.displayRenderer()
            let route = self.attachment.frameArrived(at: ProcessInfo.processInfo.systemUptime)
            if case .show = route, let renderer {
                self.enqueue(frame, on: renderer, format: format)
                return
            }
            self.deferredKeyframe.record(frame)
            guard case .holdAndReport(let held) = route else { return }
            videoLog.notice("pictures are arriving with no display layer to draw them on: \(held, privacy: .public) held on this stream so far")
        }
    }

    func askForKeyframeIfDue() {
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

    /// The half of ``enqueue(_:)`` that runs on the queue, also replays a keyframe that arrived before the display surface existed.
    func enqueue(
        _ frame: EncodedVideoFrame,
        on renderer: AVSampleBufferVideoRenderer,
        format: CMVideoFormatDescription
    ) {
        // A failed renderer is sticky: without a flush the layer refuses every later frame.
        // This runs before the keyframe gate on purpose: the flush invalidates the stream like a new config, so it must re-arm the gate and then be judged by it. In the other order an inter frame passed the gate, hit a just-emptied renderer, and the stream stayed broken.
        if renderer.status == .failed {
            videoLog.notice("renderer failed; flushing and waiting for a keyframe · \(renderer.error?.localizedDescription ?? "no error", privacy: .public)")
            renderer.flush()
            let failure = renderer.error?.localizedDescription
            self.lock.withLock {
                self.snapshot.awaitingKeyframe = true
                self.snapshot.lastError = failure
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
        if firstOfConfig {
            videoLog.notice("first frame of this stream shown: \(frame.isKeyframe ? "key" : "delta", privacy: .public), \(frame.data.count, privacy: .public) B")
        }
        self.lock.withLock {
            self.lastEnqueued = sample
            if frame.isKeyframe { self.lastKeyframeSample = sample }
            self.snapshot.framesEnqueued += 1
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
}
