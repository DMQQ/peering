import Foundation
import os

extension ClientSession {
    /// What the picture watches know: when a picture last arrived, whether the Mac described the stream, and whether this client wants one at all.
    struct PictureState {
        fileprivate var watchdog = PictureWatchdog()
        fileprivate var configWatch = VideoConfigWatch()
        fileprivate var hasConfig = false
        fileprivate(set) var lastArrivedAt: TimeInterval?
        /// Set by `.setVideoEnabled`, so the watches do not read a picture stopped on purpose as one that went missing.
        fileprivate var isWanted = true
        /// Read by the app after the session has ended.
        fileprivate(set) var delivery = VideoDeliveryRecord()
        /// Chunks in from the control stream, pictures out; the datagrams carry whole frames.
        fileprivate var chunks = VideoChunkReassembler()

        mutating func sessionBecameReady(at now: TimeInterval) {
            delivery = VideoDeliveryRecord(readyAt: now)
        }

        mutating func wanted(_ enabled: Bool) {
            isWanted = enabled
        }

        mutating func described() {
            hasConfig = true
        }

        /// Starts the count of time with no picture over: for a picture that was stopped on purpose and is asked back.
        mutating func countSilence(from now: TimeInterval) {
            lastArrivedAt = now
        }

        /// One piece of a picture too large for one control frame, or the whole picture once its last piece is in.
        mutating func ingest(_ chunk: Frame) throws -> Frame? {
            try chunks.ingest(chunk)
        }
    }

    /// Watches the picture and the control channel for a session that has stopped without saying so, which looks from both sides like a working one.
    func startVideoWatch() {
        lock.lock()
        // As in `startPinging`: not for a session torn down since it became ready.
        guard lifecycle.isReady, tasks.pictureWatch == nil else { lock.unlock(); return }
        // Measured from the moment the session became ready: three seconds of a healthy control channel with nothing arriving is the session-start probe.
        picture.lastArrivedAt = Self.monotonicNow()
        let task = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled, let self else { return }
                self.evaluatePictureWatchdog()
                self.askForDescriptionIfMissing()
                self.failIfControlHasGoneQuiet()
            }
        }
        tasks.pictureWatch = task
        lock.unlock()
    }

    /// A control channel that answers while no picture arrives: asks for a keyframe, then redials. Rules are in ``PictureWatchdog``.
    func evaluatePictureWatchdog() {
        let now = Self.monotonicNow()
        let decision = lock.withLock {
            picture.watchdog.advance(
                now: now,
                lastPictureAt: PictureWatchdog.silenceStart(lastPictureAt: picture.lastArrivedAt, readyAt: liveness.readyAt.map(SessionClock.seconds(at:)), hasVideoConfig: picture.hasConfig),
                lastControlReplyAt: lastReplySecondsLocked,
                controlRoundTripMilliseconds: liveness.roundTripMilliseconds,
                // Not before the Mac has described the stream: until then nothing has stopped, the Mac is still starting, and that wait is ``askForDescriptionIfMissing()``'s.
                applies: watchesPictureLocked && picture.hasConfig
            )
        }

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

    /// Pausing and resuming the picture is what makes a Mac send its description again, and every shipped Mac answers it. How long a Mac that has sent nothing is waited for is in ``VideoConfigWatch``.
    func askForDescriptionIfMissing() {
        let now = Self.monotonicNow()
        let step = lock.withLock {
            let step = picture.configWatch.advance(
                now: now, hasConfig: picture.hasConfig, picturesArrive: picture.delivery.firstPictureMilliseconds != nil,
                applies: watchesPictureLocked
            )
            if step == .ask { picture.delivery.noteDescriptionAsked() }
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
        case .giveUp:
            clientSessionLog.error("the Mac answered for \(Int(VideoConfigWatch.patience), privacy: .public)s and never began its stream; failing the session")
            fail("The Mac is connected but is not sending its screen.", reason: .videoLost, cause: .pictureNeverStarted)
        }
    }

    /// Whether a missing picture means anything: only on a ready session that wants one and has not told the Mac it left the foreground. Call with `lock` held.
    private var watchesPictureLocked: Bool {
        picture.isWanted && lifecycle.isReady && !clientBackgrounded
    }

    func notePictureArrived() {
        lock.withLock {
            let now = Self.monotonicNow()
            picture.lastArrivedAt = now
            picture.delivery.notePicture(at: now)
            _ = lifecycle.take(.pictureArrived)
        }
    }

    /// Monotonic seconds: `DispatchTime` rather than `Date`, so a clock sync cannot look like silence.
    static func monotonicNow() -> TimeInterval {
        SessionClock.seconds()
    }
}
