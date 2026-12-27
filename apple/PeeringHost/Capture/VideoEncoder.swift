import CoreMedia
import CoreVideo
import Foundation
import PeeringKit
import RemoteCore
import VideoToolbox
import os

let encoderLog = Logger(subsystem: "pl.dmq.peering.host", category: "encoder")

/// Lock-guarded class, not an actor: the session is a CoreFoundation handle, frames arrive on a dispatch queue, and an actor would add a hop per frame.
/// The session is created once: rebuilding costs a keyframe and a stall, so nothing tears it down to change an option. Keyframes are asked per frame via requestKeyframe().
final class VideoEncoder: @unchecked Sendable {
    private let lock = NSLock()
    /// Guarded by ``lock``. Presentation times handed to the session only go up, whichever path a frame came by.
    private var lastPresentationSeconds: Double?
    private var session: VTCompressionSession?
    private var forceKeyframePending = false
    private var encodedCount = 0
    private var droppedCount = 0
    private var dropTally = LogTally(every: .seconds(10))
    private var sessionFailed = false
    private var timings = EncodeTimings()
    private var _onFrame: (@Sendable (EncodedFrame) -> Void)?
    private var _onFailure: (@Sendable (CaptureError) -> Void)?

    let codec: VideoCodec
    let pixelSize: CGSize
    let frameRate: Int

    /// Set when VideoToolbox refused a frame or reported an error for one: after sleep or a GPU reset the session stays dead, so the pipeline replaces it instead of feeding it.
    var hasFailed: Bool { lock.withLock { sessionFailed } }

    var onFrame: (@Sendable (EncodedFrame) -> Void)? {
        get { lock.withLock { _onFrame } }
        set { lock.withLock { _onFrame = newValue } }
    }

    var onFailure: (@Sendable (CaptureError) -> Void)? {
        get { lock.withLock { _onFailure } }
        set { lock.withLock { _onFailure = newValue } }
    }

    struct Statistics: Sendable, Equatable {
        let encoded: Int
/// Frames dropped because the encoder could not keep up (frameDropped): bitrate or resolution is too much.
        let dropped: Int
        let awaitingKeyframe: Bool
    }

    /// Read once a second by the host's load check; see ``EncodeLoadGovernor``.
    func takeTimings() -> EncodeTimings.Summary? { lock.withLock { timings.drain() } }

    var statistics: Statistics {
        lock.withLock {
            Statistics(encoded: encodedCount, dropped: droppedCount, awaitingKeyframe: forceKeyframePending)
        }
    }

/// - Parameters:
///   - pixelSize: Rounded down to even: 4:2:0 chroma cannot represent odd sizes, and a window dragged odd would fail to encode.
///   - averageBitRate: Bits per second; the default scales with resolution and frame rate.
    init(
        codec: VideoCodec = .h264,
        pixelSize: CGSize,
        frameRate: Int = 60,
        averageBitRate: Int? = nil
    ) throws {
        let size = Self.encodedSize(for: pixelSize)
        let width = Int(size.width)
        let height = Int(size.height)

        self.pixelSize = CGSize(width: width, height: height)
        self.frameRate = frameRate

        let bitRate = averageBitRate ?? Self.defaultBitRate(
            pixelSize: CGSize(width: width, height: height),
            frameRate: frameRate
        )

        func makeSession(_ codec: VideoCodec) -> (VTCompressionSession?, OSStatus) {
            var session: VTCompressionSession?
            let status = VTCompressionSessionCreate(
                allocator: kCFAllocatorDefault,
                width: Int32(width),
                height: Int32(height),
                codecType: codec.codecType,
// Low-latency rate control is a create-time specification, not a property, and stops VideoToolbox building a lookahead window.
                encoderSpecification: [
                    kVTVideoEncoderSpecification_EnableLowLatencyRateControl: true,
                ] as CFDictionary,
                imageBufferAttributes: [
                    kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                ] as CFDictionary,
                compressedDataAllocator: nil,
// NULL on purpose: a session with a C callback cannot use the block-based encode call, the only variant whose callback is CM_SWIFT_SENDABLE and so legal under strict concurrency.
                outputCallback: nil,
                refcon: nil,
                compressionSessionOut: &session
            )
            return (session, status)
        }

        var (session, status) = makeSession(codec)
        var effectiveCodec = codec

// Hardware HEVC is not universal (some Intel Macs with an older AMD GPU): the only place to fall back to H.264. self.codec is what later frames and the handshake read, so a fallback is never announced as HEVC.
        if status != noErr, codec == .hevc {
            encoderLog.notice("HEVC session creation failed (VideoToolbox error \(status)); falling back to H.264")
            effectiveCodec = .h264
            (session, status) = makeSession(.h264)
        }

        self.codec = effectiveCodec

        guard status == noErr, let session else {
            throw CaptureError.encodingFailed("could not create a session (VideoToolbox error \(status))")
        }
        self.session = session

// Real time: a late frame is worse than a slightly worse one.
// PrioritizeEncodingSpeedOverQuality is not set: the low-latency rate control encoder rejects it (kVTPropertyNotSupportedErr, -12900) and it only logs a fault each launch.
        Self.set(session, kVTCompressionPropertyKey_RealTime, kCFBooleanTrue)
        Self.set(session, kVTCompressionPropertyKey_ExpectedFrameRate, NSNumber(value: frameRate))
        Self.setRate(session, bitsPerSecond: bitRate)
        Self.set(session, kVTCompressionPropertyKey_ProfileLevel, codec.profileLevel)

// A safety net, not the recovery path: a client that joins or drops frames asks for a keyframe (RemoteCommand.requestKeyframe). A keyframe at 5K is a burst of megabytes, so they are kept rare.
        Self.set(session, kVTCompressionPropertyKey_MaxKeyFrameIntervalDuration, NSNumber(value: KeyframeInterval.seconds))

// Reordering defaults to true and must be off: it buffers frames, which shows up as permanent latency. A screen share has no B-frames.
        let reordering = VTSessionSetProperty(
            session,
            key: kVTCompressionPropertyKey_AllowFrameReordering,
            value: kCFBooleanFalse
        )
        guard reordering == noErr else {
            VTCompressionSessionInvalidate(session)
            self.session = nil
            throw CaptureError.encodingFailed(
                "the encoder would not disable frame reordering (error \(reordering))"
            )
        }

// Warms the encoder so the first frame does not pay for setup; best effort.
        VTCompressionSessionPrepareToEncodeFrames(session)

        encoderLog.notice("""
            encoder ready · \(codec.codecType, privacy: .public) \
            \(width, privacy: .public)×\(height, privacy: .public) \
            @ \(frameRate, privacy: .public) fps \
            \(bitRate / 1_000_000, privacy: .public) Mbps
            """)
    }

    // MARK: - Encoding

    func encode(_ frame: CapturedFrame) throws {
        guard let session = lock.withLock({ self.session }) else {
            throw CaptureError.encodingFailed("the encoder has already been shut down")
        }

// Per frame, never by rebuilding the session; a request while busy is held for the next frame.
        var properties: CFDictionary?
        if consumeKeyframeRequest() {
// The key is `kVTEncodeFrameOptionKey_ForceKeyFrame`, a frame option passed alongside the frame.
// There is no `kVTCompressionPropertyKey_ForceKeyFrame`.
            properties = [kVTEncodeFrameOptionKey_ForceKeyFrame: true] as CFDictionary
        }

        let presentationTime = orderedPresentationTime(frame.presentationTime)
        let duration = frame.duration.isValid ? frame.duration : CMTime(value: 1, timescale: CMTimeScale(frameRate))
        // Capture the small value, not `frame`: retaining the whole frame in VideoToolbox's
        // asynchronous callback would also retain the pixel buffer after it has been submitted.
        let geometry = frame.geometry
        var infoFlags = VTEncodeInfoFlags()
        let submitted = ContinuousClock.now

// Imported into Swift as `VTCompressionSessionEncodeFrame`, not by its C name
// `VTCompressionSessionEncodeFrameWithOutputHandler`.
        let status = VTCompressionSessionEncodeFrame(
            session,
            imageBuffer: frame.pixelBuffer,
            presentationTimeStamp: presentationTime,
            duration: duration,
            frameProperties: properties,
            infoFlagsOut: &infoFlags
        ) { [weak self] status, flags, sampleBuffer in
            self?.finish(
                status: status,
                flags: flags,
                sampleBuffer: sampleBuffer,
                geometry: geometry,
                submitted: submitted
            )
        }

        guard status == noErr else {
            lock.withLock { sessionFailed = true }
            throw CaptureError.encodingFailed("the session refused a frame (VideoToolbox error \(status))")
        }

// The block gets its own copy of the flags and finish runs for every frame; counting both would double-count drops.
        if infoFlags.contains(.frameDropped) {
            encoderLog.debug("frame dropped on submit")
        }
    }

    private func orderedPresentationTime(_ time: CMTime) -> CMTime {
        lock.withLock {
            let ordered = PresentationTimeOrder.strictlyAfter(time.seconds, last: lastPresentationSeconds)
            lastPresentationSeconds = ordered
            return ordered == time.seconds ? time : CMTime(seconds: ordered, preferredTimescale: 1_000_000_000)
        }
    }

/// Safe from any thread. A new client cannot decode until a frame carries parameter sets, so it must not wait for the keyframe interval.
/// The request waits for the next frame, which on a still screen is the still-picture refresh. See ``IdleRefresh``.
    func requestKeyframe() {
        lock.withLock { forceKeyframePending = true }
    }

/// DataRateLimits caps output from the next frame; AverageBitRate settles in on its own. See BitrateKeyframePolicy for when a keyframe is still forced.
    func setBitrate(_ bitsPerSecond: Int) {
        guard let session = lock.withLock({ self.session }) else { return }
        Self.setRate(session, bitsPerSecond: bitsPerSecond)
        encoderLog.debug("bitrate updated to \(bitsPerSecond / 1000, privacy: .public) kbps")
    }

    func shutdown() {
        let (session, uncountedDrops) = lock.withLock { () -> (VTCompressionSession?, String?) in
            let current = self.session
            self.session = nil
            return (current, dropTally.takeRest())
        }
        if let uncountedDrops { encoderLog.notice("\(uncountedDrops, privacy: .public)") }
        guard let session else { return }

// Completes in-flight frames so their handlers run; otherwise the last frames are lost.
        VTCompressionSessionCompleteFrames(session, untilPresentationTimeStamp: .invalid)
        VTCompressionSessionInvalidate(session)
    }

    private func consumeKeyframeRequest() -> Bool {
        lock.withLock {
            defer { forceKeyframePending = false }
            return forceKeyframePending
        }
    }

    // MARK: - Output

    private func finish(
        status: OSStatus,
        flags: VTEncodeInfoFlags,
        sampleBuffer: CMSampleBuffer?,
        geometry: FrameGeometry,
        submitted: ContinuousClock.Instant
    ) {
// A drop is reported here with a NULL sample buffer: the encoder was handed frames faster than it could encode, so the picture will stutter.
        if flags.contains(.frameDropped) {
            let counted = lock.withLock { () -> String? in
                droppedCount += 1
                return dropTally.note("encoder dropped a frame")
            }
            if let counted { encoderLog.notice("\(counted, privacy: .public)") }
            return
        }

        guard status == noErr, let sampleBuffer else {
            let error = CaptureError.encodingFailed("the encoder produced no frame (VideoToolbox error \(status))")
            let failure = lock.withLock { () -> (@Sendable (CaptureError) -> Void)? in
                // A session already shut down is one that was replaced, and its last frames failing is no news.
                guard session != nil else { return nil }
                sessionFailed = true
                return _onFailure
            }
            failure?(error)
            return
        }

        guard let encoded = EncodedFrame.make(
            sampleBuffer,
            codec: codec,
            geometry: geometry
        ) else { return }
        let took = ContinuousClock.now - submitted
        let consumer = lock.withLock { () -> (@Sendable (EncodedFrame) -> Void)? in
            encodedCount += 1
            timings.record(milliseconds: Double(took.components.attoseconds) / 1e15 + Double(took.components.seconds) * 1000)
            return _onFrame
        }
// Outside the lock: a consumer must not be able to block the encoder thread.
        consumer?(encoded)
    }
}
