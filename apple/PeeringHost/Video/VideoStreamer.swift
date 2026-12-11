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
        /// Counted on the successful send, so a frame that never left is not bandwidth.
        var bytesSent = 0
        var audioFramesSent = 0
        var audioFramesDropped = 0
        var audioBytesSent = 0
        /// Frames discarded while a keyframe was owed. Apart from ``dropped`` (link behind): nonzero for long means a stalled capture.
        var droppedAwaitingKeyframe = 0
    }

    let lock = NSLock()
    var peer: PeerConnection?

    var quicLink: QuicFrameLink? { lock.withLock { peer?.quic } }
    var pending: EncodedVideoFrame?
    var pendingAudio = AudioSendQueue<EncodedAudioFrame>()
    /// Not reset when the picture pauses and resumes, or a muted phone would hear the Mac again; reset when the client goes.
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
    var isDirectOnTailnet: Bool { lock.withLock { peer?.directPath }?.isDirectOnTailnet ?? false }

    /// Over QUIC from the session's mover, which asks the router for nothing; otherwise from the datagram lane.
    var directPathFacts: HostEventCodes.DirectPathFacts? {
        if let directPath = lock.withLock({ peer?.directPath }) {
            return HostEventCodes.DirectPathFacts(outcome: directPath.outcome, portMapping: .notAsked)
        }
        return lock.withLock { datagrams }?.directPathFacts
    }

    var isDirectOpen: Bool {
        if let directPath = lock.withLock({ peer?.directPath }) { return directPath.isDirect }
        return lock.withLock { datagrams }?.isDirectOpen ?? false
    }

    /// Held so it can be re-sent.
    var currentConfig: VideoStreamConfig?
    /// ScreenCaptureKit emits nothing for a still desktop, so an asked-for keyframe can wait forever;
    /// a newly attached client gets this one at once while a fresh one is still requested.
    var latestKeyframe = DeferredVideoKeyframe()

    var chunkFrameID: UInt32 = 0

    var lastFrameAt: TimeInterval = 0
    var lastKeyframeAt: TimeInterval = 0
    var lastProbeAt: TimeInterval = 0
    var probeTimer: DispatchSourceTimer?

    /// How often the session's preferred transport is offered a keyframe while video is on the control channel.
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

    /// While a keyframe is owed, asks again every 250 ms: the first ask can be spent on a frame already in flight, and on a still screen the wait then lasted until it moved (the freeze).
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

    let requestKeyframe: @Sendable () -> Void

    init(requestKeyframe: @escaping @Sendable () -> Void) {
        self.requestKeyframe = requestKeyframe
    }

    var stats: Stats { lock.withLock { _stats } }
    var isAttached: Bool { lock.withLock { peer != nil } }


    // MARK: - Frames

    func submit(_ frame: EncodedVideoFrame) {
        // Sent after the lock, never while holding it.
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

            guard peer != nil else { return false }

            // The client's decoder was reset; only a keyframe can restart it.
            if awaitingKeyframe {
                guard frame.isKeyframe else {
                    _stats.droppedAwaitingKeyframe += 1
                    return false
                }
                awaitingKeyframe = false
            }

            // Probes bypass the shared pump so a lane being probed cannot hold up the one carrying the picture.
            if transport == .control, frame.isKeyframe, now - lastProbeAt >= Self.probeInterval,
               let lane = primaryLaneLocked() {
                lastProbeAt = now
                probe = (lane, encode(kind: .videoFrame, payload: frame.encoded(), on: lane))
            }

            if let waiting = pending {
                // Exactly one of the two frames is discarded, so this is always one drop.
                let kept = VideoDropPolicy.superseded(waiting, by: frame)
                let lost = kept == waiting ? frame : waiting
                pending = kept
                _stats.dropped += 1
                sendWindow.noteDrop()
                // Later deltas refer across a dropped one, smearing the picture, so nothing goes until a keyframe, asked for now.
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
