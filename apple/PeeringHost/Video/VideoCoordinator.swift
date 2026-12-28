import CoreGraphics
import CoreMedia
import Foundation
import PeeringKit
import RemoteCore
import os

let coordinatorLog = Logger(subsystem: "pl.dmq.peering.host", category: "video")

/// Owns the capture → encode → send chain, start to finish.
/// What is mutable here is read and written under `lock`, except the `on...` callbacks, which are set once at wiring before a phone can connect.
final class VideoCoordinator: @unchecked Sendable {
    let pipeline: CapturePipeline
    let streamer: VideoStreamer
    let adapter = CaptureFrameAdapter()
    let recovery = CaptureRecovery()
    let lock = NSLock()
    let diagnostics = CaptureDiagnostics()
    let hostLoad = HostLoadMonitor()

    // MARK: - Who is watching, and what

    /// Which client is being sent the picture, and which ones have asked for no frames.
    var audience = VideoAudience<PeerConnection>()
    /// The source a client chose and the one capturing now. Read and changed under `lock`, only through its methods.
    var capture = CaptureRecord()
    var applicationWindows = ApplicationWindowWatch()
    /// By client key. Absent means it did not say.
    var declaredVideoCodecs: [Data: [String]] = [:]
    /// Where pointer movement from a client's direct datagrams is applied.
    private var directInput: (@Sendable (RemoteCommand) -> Void)?

    // MARK: - The capture's life

    /// Orders asynchronous capture start/stop calls like the connection changes under `lock`, so an idle stop finishes before a replacement peer's start.
    var lifecycleTail: Task<Void, Never>?
    var captureResolution: CaptureResolution = .full
    var captureFrameRate: CaptureFrameRate = .sixty
    /// Fires if capture starts and then produces nothing at all.
    var watchdog: DispatchWorkItem?
    static let firstFrameGrace: TimeInterval = 5

    // MARK: - Rate

    /// What the client asked for, the transport the picture is on, and what the link is measured to carry.
    var rate = StreamRate<ObjectIdentifier>()
    /// Kept so the timer lives as long as the coordinator.
    var rateTimer: DispatchSourceTimer?

    // MARK: - Sound

    var currentAudioConfig: AudioStreamConfig?
    /// Counts for the log only, so a silent stream can say where it stopped.
    let audioProgress = OSAllocatedUnfairLock(initialState: AudioProgress())

    struct AudioProgress {
        var received = 0
        var rejected = 0
    }

    // MARK: - The source list

    /// When the list is pushed next, so a burst cannot become a storm. See ``refreshCatalog(immediate:)``.
    var catalogPushes = CatalogPushSchedule(interval: VideoCoordinator.catalogPushInterval)
    /// The task waiting to push it, kept to be cancelled when a change this Mac made cannot wait.
    var pendingCatalogPush: Task<Void, Never>?
    /// The catalogue is pushed every few seconds while a phone has the picker open, and its line says the same thing each time.
    var catalogLine = LogChangeGate<String>()

    // MARK: - What the host is told

    /// Fires from the capture queue, not the main actor.
    var onStatus: (@Sendable (LocalizedStringResource) -> Void)?
    var onFailure: (@Sendable (CaptureError) -> Void)?
    /// The first picture after a failure the phone was told about.
    var onCaptureRestored: (@Sendable () -> Void)?
    /// Client coordinates to screen points for the active source.
    var onInputTransform: (@Sendable (InputTransform?) -> Void)?
    var onCatalog: (@Sendable (CaptureCatalog) -> Void)?
    var onGeometry: (@Sendable (FrameGeometry) -> Void)?
    /// What is being streamed now, or `nil` when nothing is.
    var onSourceChanged: (@Sendable (CaptureSource?) -> Void)?

    init(pipeline: CapturePipeline) {
        self.pipeline = pipeline

        // Routed through the pipeline so the ask becomes a real keyframe instead of waiting out the encoder's two-second interval.
        let streamer = VideoStreamer { [weak pipeline] in
            pipeline?.requestKeyframe()
        }
        self.streamer = streamer

        pipeline.onFrame = { [weak self] encoded, source in
            self?.deliver(encoded, source: source)
        }
        pipeline.onFailure = { [weak self] error in
            self?.captureFailed(error)
        }
        pipeline.onAudio = { [weak self] sampleBuffer in
            self?.deliverAudio(sampleBuffer)
        }
        startRateGovernor()
    }

    func setCaptureFormat(resolution: CaptureResolution, frameRate: CaptureFrameRate) {
        lock.withLock {
            captureResolution = resolution
            captureFrameRate = frameRate
        }
    }

    func setDirectInput(_ apply: @escaping @Sendable (RemoteCommand) -> Void) {
        lock.withLock { directInput = apply }
    }

    /// For a lane that is about to carry a client's direct datagrams.
    func currentDirectInput() -> (@Sendable (RemoteCommand) -> Void)? {
        lock.withLock { directInput }
    }

    /// The source last started and not since lost, which is what the phone is shown.
    var liveSource: CaptureSource? { lock.withLock { capture.live } }

    /// Whether what is being captured is a canvas rather than one of the Mac's sources.
    var isShowingMosaic: Bool { lock.withLock { capture.isShowingMosaic } }

    var statistics: CapturePipeline.Statistics { pipeline.statistics }
    var streamStatistics: VideoStreamer.Stats { streamer.stats }
    var directPathKind: PathKind? { streamer.directPathKind }
    var directPathFacts: HostEventCodes.DirectPathFacts? { streamer.directPathFacts }

    // MARK: - Frame flow

    /// On VideoToolbox's thread.
    func deliver(_ encoded: EncodedFrame, source: CaptureSource) {
        cancelWatchdog()
        diagnostics.frameDelivered(from: source) { statistics.idleSamples }
        if recovery.frameDelivered() { onCaptureRestored?() }

        let prepared = adapter.adopt(encoded, sourceID: source.stableID)

        if let config = prepared.config {
            let pending = lock.withLock { audience.described() }
            if let pending {
                streamer.attach(pending, config: config)
                reportClientChange(.described)
            } else if streamer.isAttached {
                streamer.updateConfig(config)
            }
        }

        // Unconditionally: the streamer owns the decision to buffer or drop.
        streamer.submit(prepared.frame)

        if let transform = encoded.geometry.inputTransform ?? pipeline.inputTransform() {
            onInputTransform?(transform)
        }
        if source.contentMovesOnItsOwn {
            onGeometry?(encoded.geometry)
        }
    }
}
