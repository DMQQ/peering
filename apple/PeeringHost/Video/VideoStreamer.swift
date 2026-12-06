import Foundation
import PeeringKit
import RemoteCore
import os

let streamerLog = Logger(subsystem: "pl.dmq.peering.host", category: "video")

/// Delivers encoded frames to whichever client is attached to the video channel.
final class VideoStreamer: @unchecked Sendable {
    struct Stats: Equatable, Sendable {
        var sent = 0
        var dropped = 0
        var keyframesSent = 0
/// Payload bytes handed to the network, counted on the successful send rather than on submission, so
/// a frame that never left is not counted as bandwidth.
        var bytesSent = 0
        var audioFramesSent = 0
        var audioFramesDropped = 0
        var audioBytesSent = 0
/// Frames discarded because they arrived while a keyframe was owed. Counted apart from ``dropped``
/// because the two say different things: `dropped` means the link is behind, and this means the
/// stream is waiting to restart. A number that is nonzero for long is a stalled capture, not a slow
/// one.
        var droppedAwaitingKeyframe = 0
    }

    let lock = NSLock()
    var peer: PeerConnection?

    /// The served client's QUIC link, when it has one.
    var quicLink: QuicFrameLink? { lock.withLock { peer?.quic } }
    var pending: EncodedVideoFrame?
    var pendingAudio = AudioSendQueue<EncodedAudioFrame>()
    /// What the viewer last asked for. Not reset when the picture pauses and resumes, or a muted phone would hear the Mac again until it asked twice; reset when the client goes.
    var audioEnabled = true
    var audioConfig: AudioStreamConfig?
    var audioConfigOwed = false
    var loggedAudioWithoutPeer = false
    var sending = false
    var _stats = Stats()
    var sendWindow = SendWindow()

    var transport: VideoTransport = .primary
    var controlPeer: PeerConnection?
    /// A LAN client's control connection, paired with the video connection it belongs to: used only while that video connection is the one attached.
    weak var audioRouteVideo: PeerConnection?
    weak var audioRouteControl: PeerConnection?

    var datagrams: VideoDatagramLane?

    var isDirectOnLAN: Bool { lock.withLock { peer?.directPath }?.isDirectOnLAN ?? false }

    var isDirectOpen: Bool {
        if let directPath = lock.withLock({ peer?.directPath }) { return directPath.isDirect }
        return lock.withLock { datagrams }?.isDirectOpen ?? false
    }

/// The description of the stream being sent, held so it can be re-sent.
    var currentConfig: VideoStreamConfig?
/// The most recent recovery point for the current stream. ScreenCaptureKit emits no new picture for a
/// completely still desktop, so merely asking the encoder for a keyframe can wait forever. A newly
/// attached client gets this one immediately, while the encoder is still asked for a fresh keyframe
/// before any later delta is allowed through.
    var latestKeyframe = DeferredVideoKeyframe()

    var chunkFrameID: UInt32 = 0

    var lastFrameAt: TimeInterval = 0
    var lastKeyframeAt: TimeInterval = 0
    var lastProbeAt: TimeInterval = 0
    var probeTimer: DispatchSourceTimer?

/// How often the transport the session came from is offered a keyframe while video is on the control
/// channel.
    static let probeInterval: TimeInterval = 4

    static let probeQueue = DispatchQueue(label: "pl.dmq.peering.host.video.probe", qos: .utility)

/// Whether the attached client is owed a keyframe before anything else reaches it.
    var awaitingKeyframe = false

    var generation = 0

    /// When a keyframe was last asked for because a delta was dropped; under ``lock``.
    var lastDropKeyframeAt: TimeInterval = 0

    /// Holds keyframe asks while one is still going out; under ``lock``.
    var keyframeFlight = KeyframeFlight()

    /// Whether a retry of the keyframe request is already scheduled; under ``lock``.
    var keyframeRetryScheduled = false

    private static let keyframeRetryQueue = DispatchQueue(label: "pl.dmq.peering.host.video.keyframe-retry", qos: .userInitiated)

    /// While a keyframe is owed, asks again every 250 ms. The first ask can be spent on a frame already in flight, and a still screen sends nothing more to carry another: without this the wait lasted until the screen moved, which was the freeze.
    func scheduleKeyframeRetry() {
        let schedule = lock.withLock { () -> Bool in
            guard awaitingKeyframe, !keyframeRetryScheduled else { return false }
            keyframeRetryScheduled = true
            return true
        }
        guard schedule else { return }
        Self.keyframeRetryQueue.asyncAfter(deadline: .now() + .milliseconds(250)) { [weak self] in
            guard let self else { return }
            let stillOwed = self.lock.withLock { () -> Bool in
                self.keyframeRetryScheduled = false
                return self.awaitingKeyframe && self.peer != nil && self.keyframeFlight.shouldAsk()
            }
            if stillOwed { self.requestKeyframe() }
            guard self.lock.withLock({ self.awaitingKeyframe && self.peer != nil }) else { return }
            self.scheduleKeyframeRetry()
        }
    }

    /// Quicker than the encoder's own interval and slower than a slide's frame rate: a burst of drops asks once per this, not once per frame.
    static let dropKeyframeInterval: TimeInterval = 0.2

    /// Asks the capture pipeline for an immediate keyframe.
    let requestKeyframe: @Sendable () -> Void

    init(requestKeyframe: @escaping @Sendable () -> Void) {
        self.requestKeyframe = requestKeyframe
    }

    var stats: Stats { lock.withLock { _stats } }
    var isAttached: Bool { lock.withLock { peer != nil } }


    // MARK: - Frames

    func submit(_ frame: EncodedVideoFrame) {
// Set outside the lock below only when the frame is one the preferred transport is owed, so the send
// itself does not happen while holding it.
        var probe: (lane: Lane, payloads: [Data])?
        var wantsKeyframe = false

        let shouldPump = lock.withLock { () -> Bool in
            let now = Self.monotonicNow()
            lastFrameAt = now
            sendWindow.noteArrival()
            if frame.isKeyframe {
                lastKeyframeAt = now
                latestKeyframe.record(frame)
            }

// With no client there is nothing to send. The latest keyframe above is the one exception: it is the
// recovery point a client needs when the desktop stays still after attaching and ScreenCaptureKit
// therefore produces no replacement frame.
            guard peer != nil else { return false }

// The client's decoder has been reset, and only a keyframe can restart it. A delta sent here is not a
// worse first picture, it is no first picture.
            if awaitingKeyframe {
                guard frame.isKeyframe else {
                    _stats.droppedAwaitingKeyframe += 1
                    return false
                }
                awaitingKeyframe = false
            }

// While video is on the control channel, the transport it came from keeps being offered keyframes,
// see ``probeInterval``. They are not on the shared pump: a lane being probed must not be able to hold
// up the lane the picture is actually on. "The transport it came from" is whichever lane this session
// prefers, so on a relayed session that is the datagram path rather than a connection.
            if transport == .control, frame.isKeyframe, now - lastProbeAt >= Self.probeInterval,
               let lane = primaryLaneLocked() {
                lastProbeAt = now
                probe = (lane, encode(kind: .videoFrame, payload: frame.encoded(), on: lane))
            }

            if let waiting = pending {
// Exactly one of the two is discarded: either the frame that was waiting, or the one that just
// arrived. Either way it is one drop, so this is not conditional on which of them the policy chose.
                let kept = VideoDropPolicy.superseded(waiting, by: frame)
                let lost = kept == waiting ? frame : waiting
                pending = kept
                _stats.dropped += 1
                sendWindow.noteDrop()
                // A dropped delta leaves a gap that every later delta refers across, and the client cannot tell: it shows a stuck or smeared picture until the next keyframe. So nothing else goes until one does, and one is asked for now.
                if !lost.isKeyframe {
                    if !kept.isKeyframe { pending = nil }
                    awaitingKeyframe = true
                    if now - lastDropKeyframeAt >= Self.dropKeyframeInterval {
                        lastDropKeyframeAt = now
                        wantsKeyframe = keyframeFlight.shouldAsk()
                    }
                }
            } else {
                pending = frame
            }
            return !sending
        }

        if let probe { send(probe.payloads, on: probe.lane) { _ in } }
        if wantsKeyframe { requestKeyframe() }
        scheduleKeyframeRetry()
        if shouldPump { pump() }
    }




}
