import AVFoundation
import CoreGraphics
import CoreMedia
import Foundation
import PeeringKit
import RemoteCore
import os

let coordinatorLog = Logger(subsystem: "pl.dmq.peering.host", category: "video")

/// Owns the capture → encode → send chain, start to finish.
final class VideoCoordinator: @unchecked Sendable {
    let pipeline: CapturePipeline
    let streamer: VideoStreamer
    let adapter = CaptureFrameAdapter()
    let recovery = CaptureRecovery()
    let lock = NSLock()

/// Which client is being sent the picture, and which ones have asked for no frames.
    var audience = VideoAudience<PeerConnection>()
    /// Where pointer movement from a client's direct datagrams is applied; set once at wiring, read under `lock`.
    var directInput: (@Sendable (RemoteCommand) -> Void)?

    /// The source a client chose and the one capturing now. Read and changed under `lock`, only through its methods.
    var capture = CaptureRecord()
    var applicationWindows = ApplicationWindowWatch()
    var currentAudioConfig: AudioStreamConfig?
    /// Counts for the log only, so a silent stream can say where it stopped.
    let audioProgress = OSAllocatedUnfairLock(initialState: AudioProgress())

    struct AudioProgress {
        var received = 0
        var rejected = 0
    }

    /// Orders asynchronous capture start/stop calls like the connection changes under `lock`, so an idle stop finishes before a replacement peer's start.
    var lifecycleTail: Task<Void, Never>?

    /// By client key. Absent means it did not say.
    var declaredVideoCodecs: [Data: [String]] = [:]

    var captureResolution: CaptureResolution = .full
    var captureFrameRate: CaptureFrameRate = .sixty

    func setCaptureFormat(resolution: CaptureResolution, frameRate: CaptureFrameRate) {
        lock.withLock {
            captureResolution = resolution
            captureFrameRate = frameRate
        }
    }

    /// Fires if capture starts and then produces nothing at all.
    var watchdog: DispatchWorkItem?

    let diagnostics = CaptureDiagnostics()

    var pendingCatalogPush: Task<Void, Never>?

    /// When the last one went out, so a burst cannot become a storm. See ``refreshCatalog()``.
    var lastCatalogPushAt: Date?

    /// The catalogue is pushed every few seconds while a phone has the picker open, and its line says the same thing each time. Guarded by `lock`.
    var catalogLine = LogChangeGate<String>()

    var pendingCatalogPushID = 0
    var pendingCatalogPushIsWaiting = false

    static let firstFrameGrace: TimeInterval = 5

    /// Fires from the capture queue, not the main actor.
    var onStatus: (@Sendable (LocalizedStringResource) -> Void)?
    var onFailure: (@Sendable (CaptureError) -> Void)?
    /// The first picture after a failure the phone was told about.
    var onCaptureRestored: (@Sendable () -> Void)?

    /// Client coordinates to screen points for the active source.
    var onInputTransform: (@Sendable (InputTransform?) -> Void)?

    var onCatalog: (@Sendable (CaptureCatalog) -> Void)?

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

        // ScreenCaptureKit may supply interleaved or planar PCM; the wire carries interleaved Float32.
        pipeline.onAudio = { [weak self] sampleBuffer in
            // Capture keeps running: changing a live stream's audio means reconfiguring it.
            guard let self, self.streamer.isAudioEnabled else { return }
            let first = self.audioProgress.withLock { progress -> Bool in
                progress.received += 1
                return progress.received == 1
            }
            if first { coordinatorLog.notice("sound from the Mac: the first audio buffer arrived from the capture") }
            guard let prepared = Self.prepareAudio(sampleBuffer) else {
                if self.audioProgress.withLock({ progress -> Bool in
                    progress.rejected += 1
                    return progress.rejected == 1
                }) { coordinatorLog.error("sound from the Mac: an audio buffer was rejected (format not float32 PCM or unreadable)") }
                return
            }
            let configChanged = self.lock.withLock { () -> Bool in
                guard self.currentAudioConfig != prepared.config else { return false }
                self.currentAudioConfig = prepared.config
                return true
            }
            if configChanged {
                coordinatorLog.notice("sound from the Mac: sending the stream description, \(Int(prepared.config.sampleRate)) Hz, \(prepared.config.channelCount) channels")
                self.streamer.sendAudioConfig(prepared.config)
            }
            self.streamer.sendAudioFrame(prepared.frame)
        }
        startRateGovernor()
    }

    static func prepareAudio(
        _ sampleBuffer: CMSampleBuffer
    ) -> (config: AudioStreamConfig, frame: EncodedAudioFrame)? {
        let sampleCount = CMSampleBufferGetNumSamples(sampleBuffer)
        guard sampleCount > 0,
              sampleCount <= Int(Int32.max),
              let description = CMSampleBufferGetFormatDescription(sampleBuffer),
              let asbdPointer = CMAudioFormatDescriptionGetStreamBasicDescription(description)
        else { return nil }

        let asbd = asbdPointer.pointee
        let channelCount = Int(asbd.mChannelsPerFrame)
        guard asbd.mFormatID == kAudioFormatLinearPCM,
              asbd.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              asbd.mBitsPerChannel == 32,
              asbd.mSampleRate.isFinite,
              (8_000...384_000).contains(asbd.mSampleRate),
              (1...32).contains(channelCount),
              let format = AVAudioFormat(streamDescription: asbdPointer),
              let pcm = AVAudioPCMBuffer(
                  pcmFormat: format,
                  frameCapacity: AVAudioFrameCount(sampleCount)
              )
        else { return nil }

        // Before the copy: the buffer list's size follows `frameLength`, and copying into zero bytes fails with -12731 (the phone heard nothing).
        pcm.frameLength = AVAudioFrameCount(sampleCount)
        guard CMSampleBufferCopyPCMDataIntoAudioBufferList(
            sampleBuffer,
            at: 0,
            frameCount: Int32(sampleCount),
            into: pcm.mutableAudioBufferList
        ) == noErr else { return nil }

        guard let channels = pcm.floatChannelData else { return nil }
        let stride = pcm.stride
        var samples = Data(capacity: sampleCount * channelCount * MemoryLayout<Float>.size)
        for frameIndex in 0..<sampleCount {
            for channelIndex in 0..<channelCount {
                let sample = channels[channelIndex][frameIndex * stride]
                var littleEndian = sample.bitPattern.littleEndian
                withUnsafeBytes(of: &littleEndian) { samples.append(contentsOf: $0) }
            }
        }

        let timestamp = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        guard timestamp.isValid, timestamp.timescale > 0 else { return nil }
        let config = AudioStreamConfig(
            codec: .pcmFloat32,
            sampleRate: asbd.mSampleRate,
            channelCount: channelCount
        )
        let frame = EncodedAudioFrame(
            sampleCount: sampleCount,
            channelCount: channelCount,
            presentationTime: VideoTimestamp(value: timestamp.value, timescale: timestamp.timescale),
            samples: samples
        )
        return (config, frame)
    }

    var onGeometry: (@Sendable (FrameGeometry) -> Void)?

    /// What is being streamed now, or `nil` when nothing is.
    var onSourceChanged: (@Sendable (CaptureSource?) -> Void)?

    /// The source last started and not since lost, which is what the phone is shown.
    var liveSource: CaptureSource? { lock.withLock { capture.live } }

    /// Whether what is being captured is a canvas rather than one of the Mac's sources.
    var isShowingMosaic: Bool { lock.withLock { capture.isShowingMosaic } }




    // MARK: - Watchdog

    /// The client's own cap, before the lane's ceiling is applied. Nil until it has asked.
    var requestedFramesPerSecond: Int?
    var requestedBitrateKbps = 0
    var videoTransport: VideoTransport = .primary
    /// Over QUIC, the bitrate the link is measured to carry (see ``QuicRateGovernor``); nil otherwise.
    var linkCapKbps: Int?
    var rateGovernor: QuicRateGovernor?
    var governedLink: ObjectIdentifier?
    var rateTimer: DispatchSourceTimer?
    let hostLoad = HostLoadMonitor()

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
