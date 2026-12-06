import AVFoundation
import CoreGraphics
import CoreMedia
import Foundation
import PeeringKit
import RemoteCore
import os

extension VideoCoordinator {
    /// A viewer dropped frames and is waiting for a recovery point; the next encoded frame is a keyframe.
    func setParityGroup(_ group: Int) {
        streamer.setParityGroup(group)
    }

    func setAudioEnabled(_ enabled: Bool) {
        streamer.setAudioEnabled(enabled)
    }

    func requestKeyframe() {
        pipeline.requestKeyframe()
    }

    func refreshSpacePreviews() {
        pipeline.refreshSpacePreviews()
    }

    /// A source this Mac has been asked for and cannot capture, so the catalogue stops offering it.
    func markUncapturable(_ source: CaptureSource) {
        pipeline.markUncapturable(source)
    }

    func refreshSourceThumbnails() {
        pipeline.refreshSourceThumbnails()
    }

    func photographDepartingSpace(on displayID: UInt32?) async {
        await pipeline.photographDepartingSpace(on: displayID)
    }

    func watchSourceThumbnails(_ watching: Bool) {
        pipeline.watchSourceThumbnails(watching)
    }

    func snapshot(maxWidth: Int) async -> CGImage? {
        await pipeline.snapshot(maxWidth: maxWidth)
    }

    func setStreamQuality(fps: Int, bitrateKbps: Int) {
        if let framesPerSecond = StreamQualityLimits.clampedFramesPerSecond(fps) {
            lock.withLock { requestedFramesPerSecond = framesPerSecond }
        }
        if let bitrateKbps = StreamQualityLimits.clampedBitrateKbps(bitrateKbps) {
            lock.withLock { requestedBitrateKbps = bitrateKbps }
        }
        applyStreamShape()
    }

    /// Both knobs from one place, because the frame ceiling follows the rate that is actually in force, including the control channel's cap.
    func applyStreamShape() {
        let bitrateKbps = effectiveBitrateKbps
        let asked = lock.withLock { requestedFramesPerSecond }
        let ceiling = StreamShaping.framesPerSecondCeiling(bitrateKbps: bitrateKbps)
        pipeline.setFrameRateLimit(ceiling.map { min($0, asked ?? $0) } ?? asked)
        pipeline.setBitrate(bitrateKbps * 1000)
    }

    /// Moves video between the transport the client prefers and the control channel.
    func setVideoTransport(_ request: VideoTransportRequest, clientKey: Data?, controlPeer: PeerConnection) {
        let served = lock.withLock { audience.served }
        if let served, let clientKey, served.peerPublicKey != clientKey {
            // Somebody else's picture: redirecting it on a second client's say-so is what video authorization prevents.
            coordinatorLog.notice("refused a video transport request from a client that is not being served")
            return
        }
        guard served != nil else {
            // No video peer means the video connection never arrived, a failure already reported on its screen.
            coordinatorLog.notice("refused a video transport request: no video client is attached")
            return
        }

        switch request.transport {
        case .control:
            guard streamer.fallbackAnswer() == .serve else {
                coordinatorLog.notice("declined the control-channel fallback: nothing has been produced to move")
                return
            }
            guard streamer.use(transport: .control, controlPeer: controlPeer) else { return }
            lock.withLock { videoTransport = .control }
            applyStreamShape()
            coordinatorLog.notice("video moved to the control channel · \(request.reason, privacy: .public)")

        case .primary:
            streamer.use(transport: .primary, controlPeer: nil)
            lock.withLock { videoTransport = .primary }
            applyStreamShape()
            coordinatorLog.notice("video moved back to the transport the client prefers · \(request.reason, privacy: .public)")
        }
    }

    func enableVideoDatagrams(clientKey: Data?, relay: RelaySession, announcesCandidates: Bool, controlBridge: RelayControlBridge?) -> Data? {
        let served = lock.withLock { audience.served }
        if let served, let clientKey, served.peerPublicKey != clientKey {
            coordinatorLog.notice("refused a video datagram request from a client that is not being served")
            return nil
        }
        guard served != nil else {
            coordinatorLog.notice("refused a video datagram request: no video client is attached")
            return nil
        }
        guard let secret = VideoKeySchedule.randomSecret() else {
            coordinatorLog.error("no secure random for a video secret; the picture stays on the control channel")
            return nil
        }

        do {
            let lane = try VideoDatagramLane(relay: relay, secret: secret, announcesCandidates: announcesCandidates, controlBridge: controlBridge)
            lane.onInput = lock.withLock { directInput }
            guard streamer.useDatagrams(lane) else { return nil }
            coordinatorLog.notice("video is going on the relay's datagram path")
            return secret
        } catch {
            Analytics.failed(error, in: .relay, context: ["operation": "open relay datagram lane"])
            coordinatorLog.error("could not open the relay's video datagram path: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    /// For an audience that has ended or paused. Call with `lock` held.
    func forgetTransportChoiceLocked() {
        videoTransport = .primary
        requestedBitrateKbps = 0
        requestedFramesPerSecond = nil
        // Only takes leaf locks and enqueues, so nothing calls back into the coordinator.
        pipeline.setFrameRateLimit(nil)
    }

    /// The client's choice, with the control channel's ceiling on top.
    /// The client's ceiling, before the link's measurement is applied.
    var askedBitrateKbps: Int {
        lock.withLock { requestedBitrateKbps > 0 ? requestedBitrateKbps : VideoFallbackPolicy.preferredTransportBitrateKbps }
    }

    var effectiveBitrateKbps: Int { bitrateKbps(countingFirstPictureCap: true) }

    /// The budget the capture size is chosen from. Without the first-picture cap: the size is fixed for the life of the stream, and a cap that lasts one second chose half resolution for the whole session.
    var resolutionBudgetKbps: Int { bitrateKbps(countingFirstPictureCap: false) }

    private func bitrateKbps(countingFirstPictureCap: Bool) -> Int {
        lock.withLock {
            let asked = requestedBitrateKbps > 0
                ? requestedBitrateKbps
                : VideoFallbackPolicy.preferredTransportBitrateKbps
            let isFirstPictureCap = rateGovernor == nil && linkCapKbps == Self.firstPictureKbps
            let cap = countingFirstPictureCap || !isFirstPictureCap ? linkCapKbps : nil
            let linked = cap.map { min(asked, $0) } ?? asked
            guard videoTransport == .control else { return linked }
            return min(linked, VideoFallbackPolicy.controlChannelBitrateKbps)
        }
    }

    func stop() {
// Before anything else: a teardown must not be reported as a failure to capture.
        cancelWatchdog()
        lock.withLock {
            currentSource = nil
            chosenSource = nil
            audience.removeAll()
            forgetTransportChoiceLocked()
            scheduleLifecycleLocked { [weak self, pipeline] in
                await pipeline.stop()
                guard let self else { return }
                self.adapter.forget()
                self.lock.withLock { self.currentSource = nil }
            }
        }
        streamer.detach()
        onSourceChanged?(nil)
        onInputTransform?(nil)
    }
}
