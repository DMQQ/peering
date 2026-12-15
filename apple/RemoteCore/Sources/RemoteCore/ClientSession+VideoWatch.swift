import CryptoKit
import Crypto
import Foundation
import Network
import Security
import os

extension ClientSession {
    /// Watches the picture for a blocked video transport, which looks from both sides like a working session. Rules are in ``VideoFallbackPolicy``.
    func startVideoWatch() {
        lock.lock()
        // Measured from the moment the session became ready: three seconds of a healthy control channel with nothing arriving is the session-start probe.
        lastPictureAt = Self.monotonicNow()
        lastControlReplyAt = nil
        // `readyAt` is kept: it is set just before this runs and is the silence watchdog's baseline until the first pong. Clearing it here left a session whose Mac never answered connected for ever.
        lastSilenceCheckAt = nil
        silenceRestartedAt = nil
        fallbackPolicy.reset()
        pictureWatchdog.reset()
        configWatch.reset()
        guard videoWatchTask == nil else { lock.unlock(); return }
        let task = Task { [weak self] in
            var ticks = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled, let self else { return }
                self.evaluateVideoTransport()
                self.evaluatePictureWatchdog()
                self.askForDescriptionIfMissing()
                self.failIfControlHasGoneQuiet()
                ticks += 1
                if ticks % 2 == 0 { self.reportDatagramCounts() }
            }
        }
        videoWatchTask = task
        lock.unlock()
    }

    /// Forgets the fallback's state and hands back the watch to cancel. Call with `lock` held and cancel the task after releasing it: `NSLock` is not recursive.
    func stopVideoWatchLocked() -> Task<Void, Never>? {
        let task = videoWatchTask
        videoWatchTask = nil
        fallbackPolicy.reset()
        pictureWatchdog.reset()
        configWatch.reset()
        hasVideoConfig = false
        lastPictureAt = nil
        lastPathReplyAt = nil
        lastControlReplyAt = nil
        readyAt = nil
        lastSilenceCheckAt = nil
        silenceRestartedAt = nil
        moveStartedAt = nil
        carriedOntoRelayAt = nil
        movedOffRelayAt = nil
        pendingHandover = nil
        preparedRelay = nil
        videoChunks = VideoChunkReassembler()
        // A payload put back across two sessions would be made of two different Macs' pasteboards.
        clipboardChunks = ClipboardTransfer.reassembler()
        announcedTransport = .primary
        videoReconnectLadder.reset()
        // A new session starts wanting a picture. Left standing, a session that had been paused and
        // then reused would open no video socket for the whole of its second life.
        wantsPicture = true
        clientNotice.startOver()
        wantsVideoDatagrams = false
        videoOpener = nil
        // Dropped with the lane it belongs to. The sealer in particular: a new session mints a new
        // secret, so keeping this one would have the next session sealing under a key the Mac no
        // longer holds.
        videoSealer = nil
        pathPingLedger = PingLedger()
        pathLatency = LatencyWindow(length: ClientSession.latencyWindow)
        datagramFailures = 0
        reportedDatagramFailure = false
        lanePingTask?.cancel()
        lanePingTask = nil
        return task
    }

    /// Ends a session the network has stopped carrying without saying so: after a network change nothing fails, and the picture stays on its last frame. A session that recovers within the window is left alone.
    /// A backgrounded app is frozen by iOS with its sockets open, and the first check after it runs again would read that time as silence. Ping instead, and judge by the answer.
    func failIfControlHasGoneQuiet() {
        let now = Self.monotonicNow()
        let moveUnderway = lock.withLock { quicDirectPath }?.isMovingToRelay ?? false
        lock.lock()
        let previousCheckAt = lastSilenceCheckAt
        // A picture or a path pong both prove the Mac is sending to this phone; the path pong also on a still screen, where no picture comes.
        let routeAnsweredAt = [lastPictureAt, lastPathReplyAt].compactMap { $0 }.max()
        let verdict = Self.controlSilence.judge(
            isReady: state == .ready,
            readyAt: readyAt,
            lastReplyAt: lastControlReplyAt,
            restartedAt: silenceRestartedAt,
            previousCheckAt: previousCheckAt,
            lastPictureAt: routeAnsweredAt,
            moveUnderway: moveUnderway,
            now: now
        )
        lastSilenceCheckAt = now
        if verdict == .resumedFromFreeze { silenceRestartedAt = now }
        let silentSince = lastControlReplyAt ?? readyAt
        // Pong delays behind a keyframe burst are not a dead link while pictures keep arriving; showing Reconnecting or moving to the relay then was a false alarm.
        let routeAnswering = routeAnsweredAt.map { now - $0 < ControlSilence.stallAfter } ?? false
        let quietFor = silentSince.map { now - $0 } ?? 0
        let stalled = ControlSilence.showsStall(routeAnswering: routeAnswering, quietFor: quietFor) && Self.controlSilence.isStalled(isReady: state == .ready, readyAt: readyAt, lastReplyAt: lastControlReplyAt, restartedAt: silenceRestartedAt, now: now)
        let moveWentUnanswered = CarryOverPolicy.moveWentUnanswered(movedAt: carriedOntoRelayAt, restartedAt: silenceRestartedAt, lastReplyAt: lastControlReplyAt, now: now)
            || CarryOverPolicy.moveWentUnanswered(movedAt: movedOffRelayAt, restartedAt: silenceRestartedAt, lastReplyAt: lastControlReplyAt, now: now, after: CarryOverPolicy.answerAfterDirectMove)
        let stallChanged = stalled != reportedStall
        reportedStall = stalled
        let followed = HandoverReport.macFollowed(movedAt: carriedOntoRelayAt, lastReplyAt: lastControlReplyAt)
        let handover = followed ? settleHandoverLocked(.followed, now: now) : moveWentUnanswered ? settleHandoverLocked(.unanswered, now: now) : nil
        lock.unlock()
        if stallChanged { emit(.linkStalled(stalled)) }
        if let handover { emit(.handover(handover)) }
        if !routeAnswering { carryOverIfSilent(silentFor: silentSince.map { now - $0 }, now: now) }
        if moveWentUnanswered {
            clientSessionLog.error("the move onto the relay has had no answer from the Mac; redialling instead")
            fail(Self.stoppedAnswering, reason: .unresponsive, cause: .hostUnresponsive)
            return
        }

        switch verdict {
        case .healthy:
            return
        case .resumedFromFreeze:
            let frozenFor = previousCheckAt.map { Int(now - $0) } ?? 0
            clientSessionLog.notice("the app was not running for \(frozenFor, privacy: .public)s; asking the Mac instead of judging by the silence")
            sendPing()
        case .expired:
            guard let silentSince else { return }
            let route = lastPathReplyAt.map { "the route answered \(String(format: "%.1f", now - $0))s ago" } ?? "no path pong"
            clientSessionLog.error("the control channel has not answered for \(Int(now - silentSince), privacy: .public)s (\(route, privacy: .public)); failing the session")
            fail(Self.stoppedAnswering, reason: .unresponsive, cause: .hostUnresponsive)
        }
    }

    func evaluateVideoTransport() {
        let now = Self.monotonicNow()
        // Over QUIC the picture and the control channel are one connection, so moving between them cures nothing and costs a keyframe.
        let onQuic = connection()?.isQuic == true
        lock.lock()
        let decision = fallbackPolicy.advance(
            now: now,
            lastPictureAt: lastPictureAt,
            lastControlReplyAt: lastControlReplyAt,
            applies: _videoFallbackEnabled && !onQuic && state == .ready && !clientBackgrounded
        )
        lock.unlock()

        switch decision {
        case .none:
            break

        case .useControlChannel:
            // A request, not an instruction: the host will not move a picture it is not producing. The ask repeats on its own schedule, see ``VideoFallbackPolicy``, while the screen is told once.
            connection()?.send(.videoTransport, VideoTransportRequest(
                transport: .control,
                reason: "no picture for \(Int(VideoFallbackPolicy.silenceBeforeFallback))s "
                    + "on a control channel that is answering"
            ))
            // The counters ride with the note: a failed lane is only explicable with the numbers from when it failed, and settings cannot be opened mid-session.
            announce(.control, note: "No video is arriving. Asking the Mac to send the picture over the control channel. Datagram lane: \(datagramCounts.summary).")

        case .usePrimaryTransport:
            connection()?.send(.videoTransport, VideoTransportRequest(
                transport: .primary,
                reason: "video is arriving again on the transport it prefers"
            ))
            announce(.primary, note: "Video is arriving again on the faster path. Datagram lane: \(datagramCounts.summary).")
        }
    }

    /// The lanes the transport fallback cannot reach: QUIC, a LAN session, and a session already on the control lane with still no picture.
    func evaluatePictureWatchdog() {
        let now = Self.monotonicNow()
        let onQuic = connection()?.isQuic == true
        lock.lock()
        let covered = onQuic || !_videoFallbackEnabled || fallbackPolicy.isFallback
        let decision = pictureWatchdog.advance(
            now: now,
            lastPictureAt: PictureWatchdog.silenceStart(lastPictureAt: lastPictureAt, readyAt: readyAt, hasVideoConfig: hasVideoConfig),
            lastControlReplyAt: lastControlReplyAt,
            controlRoundTripMilliseconds: latency.reported,
            applies: covered && wantsPicture && state == .ready && !clientBackgrounded
        )
        lock.unlock()

        switch decision {
        case .none:
            break
        case .requestKeyframe:
            clientSessionLog.notice("no picture for a while on a control channel that answers; asking for a keyframe")
            connection()?.send(.requestKeyframe)
        case .redial:
            clientSessionLog.error("keyframe requests got no picture; failing the session so it redials")
            fail("The picture stopped arriving.", reason: .videoLost, cause: .videoLost)
        }
    }

    /// Pausing and resuming the picture is what makes a Mac send its description again, and every shipped Mac answers it.
    func askForDescriptionIfMissing() {
        let now = Self.monotonicNow()
        let step = lock.withLock {
            let step = configWatch.advance(now: now, readyAt: readyAt, hasConfig: hasVideoConfig, applies: wantsPicture && state == .ready && !clientBackgrounded)
            if step == .ask { videoDelivery.noteDescriptionAsked() }
            return step
        }
        switch step {
        case .wait:
            return
        case .ask:
            clientSessionLog.notice("no stream description from the Mac since the session became ready; asking it to send the picture again")
            send(.setVideoEnabled(false))
            send(.setVideoEnabled(true))
        case .redial:
            clientSessionLog.error("the Mac never described the stream after being asked; failing the session so it redials")
            fail("The Mac is connected but sends no picture.", reason: .videoLost, cause: .videoLost)
        }
    }

    /// Hands the lane's counters to the watcher. Silent until there is a lane: zeros would read as a present, idle lane.
    func reportDatagramCounts() {
        guard lock.withLock({ videoDatagrams != nil }) else { return }
        emit(.datagramCounts(datagramCounts))
        let loss = lock.withLock { videoOpener?.sampleLoss() }
        if let loss { emit(.datagramLoss(loss)) }
    }

    /// Says which lane the picture is on, once per change: the ask repeats but the note is read by a person.
    func announce(_ transport: VideoTransport, note: String) {
        let changed = lock.withLock { () -> Bool in
            guard announcedTransport != transport else { return false }
            announcedTransport = transport
            videoDelivery.note(transport: transport)
            return true
        }
        guard changed else { return }
        emit(.video(.transport(transport)))
        emit(.note(note))
    }

    func note(pictureOn transport: VideoTransport) {
        lock.withLock {
            let now = Self.monotonicNow()
            lastPictureAt = now
            videoDelivery.notePicture(at: now)
            if connectStage == .ready { connectStage = .streaming }
            if transport == .primary { fallbackPolicy.notePrimaryPicture() }
        }
    }

    /// Monotonic seconds: `DispatchTime` rather than `Date`, so a clock sync cannot look like silence.
    static func monotonicNow() -> TimeInterval {
        SessionClock.seconds()
    }
}
