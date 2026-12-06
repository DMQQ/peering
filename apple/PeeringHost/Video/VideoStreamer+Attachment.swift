import Foundation
import PeeringKit
import RemoteCore
import os

extension VideoStreamer {
    func attach(_ peer: PeerConnection, config: VideoStreamConfig) {
        let abandoned = lock.withLock { () -> VideoDatagramLane? in
            generation += 1
            keyframeFlight.reset()
        // Cleared only when the audience changes: the client's lane request can arrive before this attach.
            let abandoned = self.peer != nil && self.peer !== peer ? datagrams : nil
            if abandoned != nil { datagrams = nil }
            self.peer = peer
            pending = latestKeyframe.latest(matching: config)
            pendingAudio.reset()
            audioConfigOwed = audioConfig != nil
            awaitingKeyframe = true
        // Held true until the config lands: a decoder given a frame before its parameter sets cannot start.
            sending = true
            transport = .primary
            controlPeer = nil
            return abandoned
        }
        abandoned?.cancel()
        stopProbeTimer()
        sendConfig(config, to: peer)
        requestKeyframe()
        streamerLog.notice("video client attached · \(config.pixelWidth)×\(config.pixelHeight) \(config.codec.rawValue, privacy: .public)")
    }

    /// Moves video onto the control channel, or back to the transport the session prefers.
    @discardableResult
    func use(transport: VideoTransport, controlPeer: PeerConnection?) -> Bool {
        let (stopped, resend) = lock.withLock {
            () -> (DispatchSourceTimer?, (config: VideoStreamConfig, peer: PeerConnection)?) in
            self.transport = transport
            self.controlPeer = controlPeer
            pending = nil

            guard transport == .control, let controlPeer, let config = currentConfig else {
                let timer = transport == .primary ? probeTimer : nil
                if transport == .primary { probeTimer = nil }
                return (timer, nil)
            }

        // The new lane's decoder needs the description then a keyframe; `sending` holds frames until the description is written.
            awaitingKeyframe = true
            sending = true
            // A still screen never answers the keyframe request below, so without the held one the move delivers nothing.
            pending = latestKeyframe.latest(matching: config)
            pendingAudio.removeAll()
            audioConfigOwed = audioConfig != nil
            return (nil, (config, controlPeer))
        }
        stopped?.cancel()

        if let resend {
            sendConfig(resend.config, to: resend.peer)
            requestKeyframe()
            ensureProbeTimer()
            streamerLog.notice("video is on the control channel; the preferred transport is probed with keyframes")
            return true
        }

        if transport == .control {
            lock.withLock {
                self.transport = .primary
                self.controlPeer = nil
            }
            streamerLog.notice("the control channel was asked for before the stream had a description")
            return false
        }

        requestKeyframe()
        streamerLog.notice("video is back on the transport the client prefers")
        return true
    }

    /// Installs the relay's datagram lane, or takes it away.
    func setParityGroup(_ group: Int) {
        lock.withLock { datagrams }?.setParityGroup(group)
    }

    @discardableResult
    func useDatagrams(_ lane: VideoDatagramLane?) -> Bool {
        let previous = lock.withLock { () -> VideoDatagramLane? in
            let previous = datagrams
            datagrams = lane
            guard lane != nil else { return previous }
        // Unlike a move to control, nothing queued is discarded: the client already has the description.
            awaitingKeyframe = true
            return previous
        }
        guard previous !== lane else { return lane != nil }
        previous?.cancel()

        guard lane != nil else {
            streamerLog.notice("the relay's video datagram path was taken away")
            return false
        }
        lane?.start()
        requestKeyframe()
        streamerLog.notice("video is on the relay's datagram path")
        return true
    }

    func fallbackAnswer() -> HostFallbackGate.Answer {
        lock.withLock {
            guard peer != nil else { return .decline }
            let heldKeyframe = currentConfig.flatMap { latestKeyframe.latest(matching: $0) }
            return HostFallbackGate.answer(
                now: Self.monotonicNow(),
                lastProducedAt: lastFrameAt > 0 ? lastFrameAt : nil,
                holdsRecoveryPoint: heldKeyframe != nil
            )
        }
    }

    func detach() {
        let (wasAttached, lane) = lock.withLock { () -> (Bool, VideoDatagramLane?) in
            generation += 1
            keyframeFlight.reset()
            let had = peer != nil
            let lane = datagrams
            datagrams = nil
            peer = nil
            pending = nil
            pendingAudio.removeAll()
            audioConfigOwed = false
            audioEnabled = true
            sending = false
            transport = .primary
            controlPeer = nil
            currentConfig = nil
            return (had, lane)
        }
        lane?.cancel()
        stopProbeTimer()
        if wasAttached {
            let stats = self.stats
            streamerLog.notice("""
                video client detached · sent \(stats.sent, privacy: .public), \
                \(stats.keyframesSent, privacy: .public) keyframe(s), \
                dropped \(stats.dropped, privacy: .public), \
                \(stats.droppedAwaitingKeyframe, privacy: .public) discarded awaiting a keyframe
                """)
        }
    }

    /// Detaches, but only if `peer` is the connection currently attached. Returns whether it detached.
    @discardableResult
    func detach(ifAttachedTo peer: PeerConnection) -> Bool {
        guard lock.withLock({ self.peer === peer }) else { return false }
        detach()
        return true
    }

    func updateConfig(_ config: VideoStreamConfig) {
        guard let peer = lock.withLock({ self.peer }) else { return }
        lock.withLock {
            generation += 1
            keyframeFlight.reset()
            pending = nil
            latestKeyframe.reset()
            awaitingKeyframe = true
            sending = true
        }
        // ``sendConfig(_:to:)`` also writes to the control channel when the picture is there.
        sendConfig(config, to: peer)
        requestKeyframe()
        streamerLog.notice("video config updated · \(config.sourceID, privacy: .public) \(config.pixelWidth)×\(config.pixelHeight)")
    }
}
