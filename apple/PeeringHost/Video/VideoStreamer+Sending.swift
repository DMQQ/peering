import Foundation
import PeeringKit
import RemoteCore
import os

extension VideoStreamer {
    func sendConfig(_ config: VideoStreamConfig, to peer: PeerConnection) {
        guard let json = try? JSONEncoder().encode(config) else {
            streamerLog.error("could not encode the video config; the client will see no video")
            return
        }

        // The picture's lane goes last, since its acceptance resumes the pump. A probed lane needs the
        // description too, or its keyframes cannot be decoded.
        let planned = lock.withLock { () -> (targets: [Wrapping], generation: Int) in
            currentConfig = config
            let (carrying, probed) = lanesLocked(fallback: peer)
            let lanes = (probed.map { [$0] } ?? []) + [carrying]
            return (lanes.map(wrappingLocked), gate.generation)
        }

        for (index, target) in planned.targets.enumerated() {
            let payloads = Self.encode(kind: .videoConfig, payload: json, in: target)
            guard index == planned.targets.count - 1 else {
                send(payloads, on: target.lane) { _ in }
                continue
            }
            send(payloads, on: target.lane) { [weak self] _ in
                guard let self else { return }
                let current = lock.withLock { self.gate.descriptionWritten(generation: planned.generation) }
                if current { pump() }
            }
        }
    }

/// Somewhere an encoded frame can go.
    enum Lane {
        case peer(PeerConnection)
        case datagrams(VideoDatagramLane)
    }

    /// How one payload goes on one lane. Settled under ``lock``; the copying and sealing it decides on is done outside, where a big picture holds nothing up.
    struct Wrapping {
        let lane: Lane
        /// Set when the payload is cut up for the control channel.
        let chunkFrameID: UInt32?
    }

    enum Outgoing {
        case video(EncodedVideoFrame)
        case audioConfig(AudioStreamConfig)
        case audio(EncodedAudioFrame)

        /// Nil for audio, which the keyframe bookkeeping ignores.
        var videoIsKeyframe: Bool? {
            guard case .video(let frame) = self else { return nil }
            return frame.isKeyframe
        }
    }

    func pump() {
        let chosen: (item: Outgoing, wrapping: Wrapping, generation: Int)? = lock.withLock {
            guard gate.mayStartSend, let lane = destinationLocked(), let item = takeNextItemLocked(),
                  let generation = gate.beginSend(isKeyframe: item.videoIsKeyframe) else { return nil }
            return (item, wrappingLocked(on: lane), generation)
        }
        guard let outgoing = chosen else { return }
        // One item at a time: the gate is busy until this one is away, so nothing overtakes it here.
        let payloads = Self.payloads(for: outgoing.item, in: outgoing.wrapping)
        guard !payloads.isEmpty else {
            lock.withLock { gate.abandonSend(generation: outgoing.generation) }
            return
        }

        let sendStartedAt = Self.monotonicNow()
        send(payloads, on: outgoing.wrapping.lane) { [weak self] error in
            guard let self else { return }

            var summary: String?
            let completion = lock.withLock { () -> VideoDeliveryGate.SendCompletion? in
                guard let completion = self.gate.sendFinished(generation: outgoing.generation, isKeyframe: outgoing.item.videoIsKeyframe) else {
                    return nil
                }
                if error == nil { summary = self.countSentLocked(outgoing.item, startedAt: sendStartedAt) }
                return completion
            }

            if let summary { streamerLog.notice("\(summary, privacy: .public)") }
            if let error {
                streamerLog.error("video send failed: \(error.localizedDescription, privacy: .public)")
            }
            if completion?.keyframeAskDue == true { requestKeyframe() }
            if completion != nil { pump() }
        }
    }

    /// Owed audio description first, then audio and picture taking turns.
    private func takeNextItemLocked() -> Outgoing? {
        if audioConfigOwed, let audioConfig {
            audioConfigOwed = false
            return .audioConfig(audioConfig)
        }
        if let audio = pendingAudio.popForTurn(pictureWaiting: pending != nil) { return .audio(audio) }
        guard let video = pending else { return nil }
        pending = nil
        return .video(video)
    }

    /// Counted on the send that landed: an item that never left is not bandwidth. Returns the send window's periodic summary, if one is due.
    private func countSentLocked(_ item: Outgoing, startedAt: TimeInterval) -> String? {
        switch item {
        case .video(let frame):
            _stats.sent += 1
            _stats.bytesSent += frame.data.count + EncodedVideoFrame.headerSize
            if frame.isKeyframe { _stats.keyframesSent += 1 }
            let now = Self.monotonicNow()
            return sendWindow.noteSent(tookSeconds: now - startedAt, at: now)
        case .audio(let frame):
            _stats.audioFramesSent += 1
            _stats.audioBytesSent += frame.samples.count + EncodedAudioFrame.headerSize
            return nil
        case .audioConfig:
            return nil
        }
    }

/// Sends one item's payloads to one lane, reporting when the last of them is away.
    func send(
        _ payloads: [Data],
        on lane: Lane,
        completion: @escaping @Sendable (Error?) -> Void
    ) {
        guard !payloads.isEmpty else {
            completion(nil)
            return
        }
        switch lane {
        case .peer(let peer):
            var remaining = payloads
            let final = remaining.removeLast()
            for leading in remaining { peer.send(leading) }
            peer.send(final, completion: completion)
        case .datagrams(let lane):
            lane.send(payloads, completion: completion)
        }
    }

    func destinationLocked() -> Lane? {
        guard transport == .control else { return primaryLaneLocked() }
        if let controlPeer { return .peer(controlPeer) }
        return primaryLaneLocked()
    }

    /// The lane carrying the picture, and the lane being probed while the picture is elsewhere.
    func lanesLocked(fallback peer: PeerConnection) -> (carrying: Lane, probed: Lane?) {
        let primary = primaryLaneLocked() ?? .peer(peer)
        guard transport == .control else { return (primary, nil) }
        let control = controlPeer.map(Lane.peer) ?? primary
        return (control, Self.sameLane(control, primary) ? nil : primary)
    }

    static func sameLane(_ one: Lane, _ other: Lane) -> Bool {
        switch (one, other) {
        case (.peer(let a), .peer(let b)): return a === b
        case (.datagrams(let a), .datagrams(let b)): return a === b
        default: return false
        }
    }

/// The transport this session prefers, which is the relay's datagram path when it has one.
    func primaryLaneLocked() -> Lane? {
        if let datagrams { return .datagrams(datagrams) }
        return peer.map(Lane.peer)
    }

    /// Call with `lock` held: two frames must not get the same chunk identity.
    func wrappingLocked(on lane: Lane) -> Wrapping {
        guard case .peer = lane, transport == .control else { return Wrapping(lane: lane, chunkFrameID: nil) }
        chunkFrameID &+= 1
        return Wrapping(lane: lane, chunkFrameID: chunkFrameID)
    }

    private static func payloads(for item: Outgoing, in wrapping: Wrapping) -> [Data] {
        switch item {
        case .video(let frame):
            return encode(kind: .videoFrame, payload: frame.encoded(), in: wrapping)
        case .audioConfig(let config):
            guard let json = try? JSONEncoder().encode(config) else {
                streamerLog.error("could not encode the audio config; audio is disabled for this stream")
                return []
            }
            return encode(kind: .audioConfig, payload: json, in: wrapping)
        case .audio(let frame):
            return encode(kind: .audioFrame, payload: frame.encoded(), in: wrapping)
        }
    }

    /// One payload, as the bytes that go on one lane. Not to be called with `lock` held.
    static func encode(kind: MessageKind, payload: Data, in wrapping: Wrapping) -> [Data] {
        switch wrapping.lane {
        case .datagrams(let lane):
            return lane.seal(kind: kind, payload: payload)
        case .peer:
            guard let chunkFrameID = wrapping.chunkFrameID else {
                return [FrameEncoder.encode(Frame(kind: kind, payload: payload))]
            }
            return VideoChunkEncoder.encode(kind: kind, payload: payload, frameID: chunkFrameID)
                .map(FrameEncoder.encode)
        }
    }
}
