import AVFoundation
import CoreGraphics
import CoreMedia
import Foundation
import PeeringKit
import RemoteCore
import os

extension VideoCoordinator {
    func handleVideoConnection(_ peer: PeerConnection) {
        // Weak: the connection owns this closure, and a strong capture leaks it so a disconnected client keeps receiving frames.
        let announced = peer.onClose
        peer.onClose = { [weak self, weak peer] error in
            announced?(error)
            guard let peer else { return }
            self?.videoPeerClosed(peer)
        }
        serve(peer)
    }

    /// Attaches a client's video connection, or holds it until the stream has a description.
    func serve(_ peer: PeerConnection) {
        let config = adapter.config
        lock.withLock {
            audience.connected(peer, described: config != nil)
            scheduleEnsureCapturingLocked(generation: audience.generation)
        }

        capFirstPicture()
        if let config {
            streamer.attach(peer, config: config)
        }
        reportClientChange(config == nil ? .waiting : .attached)
        startHeartbeat()
    }

    /// A cold connection took seconds to carry a full-rate keyframe, dropping every frame behind it. The governor's first reading replaces this.
    private func capFirstPicture() {
        let capped = lock.withLock { () -> Bool in
            guard rateGovernor == nil, linkCapKbps == nil else { return false }
            linkCapKbps = Self.firstPictureKbps
            return true
        }
        if capped { applyStreamShape() }
    }

    static let firstPictureKbps = 1_500

    /// Turns the picture on or off for one client, and touches nothing else.
    func setVideoEnabled(_ enabled: Bool, clientKey: Data?) {
        if enabled {
            resumeVideo(clientKey: clientKey)
        } else {
            pauseVideo(clientKey: clientKey)
        }
    }

    /// Stops sending frames to a client, keeping its connection.
    func pauseVideo(clientKey: Data?) {
        var superseded: [PeerConnection] = []
        let attached = lock.withLock { () -> PeerConnection? in
            guard let served = audience.served, served.peerPublicKey == clientKey else {
                // Not the served client: one client is served at a time, so there is nothing to stop.
                return nil
            }

            let seat = audience.pause(served)
            superseded = audience.dropPaused { $0 !== served && $0.peerPublicKey == clientKey }
            // Left standing, the resumed picture would stay capped by a measurement taken before the pause.
            forgetTransportChoiceLocked()
            scheduleStopIfIdleLocked(generation: audience.generation)
            return seat == .attached ? served : nil
        }

        superseded.forEach { $0.cancel() }
        guard let attached else { return }
        // Only if this connection is the one being served. See `detach(ifAttachedTo:)`.
        _ = streamer.detach(ifAttachedTo: attached)
        coordinatorLog.notice("video paused by the client · its session stays up")
        reportClientChange(.paused)
    }

    func resumeVideo(clientKey: Data?) {
        let resumed = lock.withLock {
            audience.newestPaused { $0.peerPublicKey == clientKey }
        }
        guard let resumed else { return }
        reportClientChange(.resumed)
        serve(resumed)
    }

    func videoPeerClosed(_ peer: PeerConnection) {
        let seat = lock.withLock { () -> VideoAudience<PeerConnection>.Seat in
            let departure = audience.closed(peer)

            // Neither a paused nor an unrelated connection may advance the generation: that would discard
            // the served connection's queued start and leave a capture that never starts.
            guard departure == .waiting || departure == .attached else { return departure }

            chosenSource = nil
            // Left standing, the next client would inherit a capped picture chosen for a link that is gone.
            forgetTransportChoiceLocked()
            scheduleStopIfIdleLocked(generation: audience.generation, after: Self.keepCapturingAfterDrop)
            return departure
        }

        switch seat {
        case .attached:
            // Only if this connection is the one being served. See `detach(ifAttachedTo:)`.
            _ = streamer.detach(ifAttachedTo: peer)
            coordinatorLog.notice("video client disconnected")
            reportClientChange(.closedAttached)
        case .waiting:
            coordinatorLog.notice("waiting video client disconnected")
            reportClientChange(.closedWaiting)
        case .unrelated, .paused:
            break
        }
    }

    /// Appends work while `lock` is held. The operation itself never runs under the lock.
    func scheduleLifecycleLocked(_ operation: @escaping @Sendable () async -> Void) {
        let previous = lifecycleTail
        lifecycleTail = Task {
            if let previous { await previous.value }
            await operation()
        }
    }

    /// How long a freshly attached client has to name its source before this Mac picks. Short, since
    /// a client that never asks pays it on every connect.
    static let firstAskGrace = Duration.milliseconds(300)
    static let firstAskPoll = Duration.milliseconds(20)

    func scheduleEnsureCapturingLocked(generation: UInt64) {
        recovery.reset()
        scheduleLifecycleLocked { [weak self] in
            guard let self, self.hasAudience(generation: generation) else { return }

            // A just-attached client usually names its last source within a round trip; starting the default
            // display meanwhile shows a desktop that is replaced a moment later.
            let deadline = ContinuousClock.now + Self.firstAskGrace
            while ContinuousClock.now < deadline, self.lock.withLock({ self.chosenSource }) == nil {
                try? await Task.sleep(for: Self.firstAskPoll)
            }
            guard self.hasAudience(generation: generation) else { return }

            do {
                try await self.ensureCapturing()
                guard self.hasAudience(generation: generation) else { return }
                self.pipeline.requestKeyframe()
            } catch {
                self.onFailure?(error as? CaptureError ?? .encodingFailed("\(error)"))
            }
        }
    }

    /// How long capture outlives a dropped viewer, so a reconnect gets a keyframe at once. A pause
    /// stops at once, since saving battery is what it asked for.
    static let keepCapturingAfterDrop = Duration.seconds(15)

    /// Not a sleep on the lifecycle queue, which would hold up the next viewer's start.
    func scheduleStopIfIdleLocked(generation: UInt64, after delay: Duration) {
        Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard let self else { return }
            self.lock.withLock {
                guard self.audience.generation == generation else { return }
                self.scheduleStopIfIdleLocked(generation: generation)
            }
        }
    }

    func scheduleStopIfIdleLocked(generation: UInt64) {
        scheduleLifecycleLocked { [weak self] in
            guard let self, self.isIdle(generation: generation) else { return }
            self.cancelWatchdog()
            await self.pipeline.stop()
            self.adapter.forget()
            let remainsIdle = self.lock.withLock { () -> Bool in
                self.currentSource = nil
                return self.audience.generation == generation && self.audience.isIdle
            }
            self.onInputTransform?(nil)
            if remainsIdle {
                // A paused client is still here; "no video clients" over a live session reads as a bug.
                let paused = self.lock.withLock { !self.audience.pausedConnections.isEmpty }
                let reason: LocalizedStringResource = paused
                    ? "Capture stopped · paused by the client"
                    : "Capture stopped · no video clients"
                HostTelemetry.video(.captureStopped(paused ? .pausedByClient : .noViewers))
                self.onStatus?(reason)
                coordinatorLog.notice("\(reason.englishText, privacy: .public)")
            }
        }
    }

    func hasAudience(generation: UInt64) -> Bool {
        lock.withLock {
            audience.generation == generation && !audience.isIdle
        }
    }

    func isIdle(generation: UInt64) -> Bool {
        lock.withLock {
            audience.generation == generation && audience.isIdle
        }
    }
}
