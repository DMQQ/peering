import Foundation
import os

extension ClientSession {
    /// What the session knows about whether the Mac still answers: the pings in flight, when it last answered, and what the silence watchdog last saw.
    struct Liveness {
        /// The pings in flight and their window; the rules live in ``PingLedger`` and ``LatencyWindow`` so tests can drive timing.
        fileprivate var pingLedger = PingLedger()
        fileprivate var latency = LatencyWindow(length: ClientSession.latencyWindow)
        /// The silence watchdog's baseline until the first pong arrives. Without it, a session whose first pong is late would be judged against a silence that began before it existed.
        fileprivate(set) var readyAt: TimeInterval?
        /// A pong is the only proof the control channel works.
        fileprivate(set) var lastReplyAt: TimeInterval?
        /// The last answer to a ping on the datagram path: proof the route carries both ways, whatever the control channel is waiting on.
        fileprivate var lastPathReplyAt: TimeInterval?
        /// When the silence watchdog last ran, and when it last found the app had been frozen or the path moved. Both are `ControlSilence`'s inputs.
        fileprivate var lastSilenceCheckAt: TimeInterval?
        fileprivate var silenceRestartedAt: TimeInterval?
        fileprivate var reportedStall = false

        var roundTripMilliseconds: Double? { latency.reported }

        mutating func becameReady(at now: TimeInterval) {
            readyAt = now
        }

        mutating func pathAnswered(at now: TimeInterval) {
            lastPathReplyAt = now
        }

        /// A move is a new path to judge: the silence that caused it must not end the session before the move has had its turn.
        mutating func pathMoved(at now: TimeInterval) {
            silenceRestartedAt = now
        }

        /// Whether the screen should say the link is stalled as a move starts, recorded as said. See ``CarryOverPolicy/raisesStallAsMoveStarts(isReportedMove:alreadyStalled:)``.
        mutating func raisesStallAsMoveStarts(isReportedMove: Bool) -> Bool {
            let raises = CarryOverPolicy.raisesStallAsMoveStarts(isReportedMove: isReportedMove, alreadyStalled: reportedStall)
            if raises { reportedStall = true }
            return raises
        }
    }

    static let pingInterval: Duration = .seconds(1)

    /// A phone's Wi-Fi radio dozes between packets, and a ping a second is just often enough to pay the wake-up each time: the log showed 30 to 230 ms on an idle LAN session where a streaming one answered in 10. A packet every 150 ms keeps it awake. Only on the LAN, where it costs nothing but battery.
    static let lanKeepAliveInterval: Duration = .milliseconds(150)

    /// How long a round trip stays in the reported figure: a duration, not a count, so one bad round trip does not own it.
    static let latencyWindow: TimeInterval = 10

    func startPinging() {
        lock.lock()
        // A teardown can land between the session becoming ready and this call: started then, the task outlived the session it was for.
        guard lifecycle.isReady, tasks.pings == nil else { lock.unlock(); return }
        let task = Task { [weak self] in
            var sincePing = Duration.zero
            while !Task.isCancelled {
                let keepsRadioAwake = self?.keepsRadioAwake ?? false
                let step = keepsRadioAwake ? Self.lanKeepAliveInterval : Self.pingInterval
                try? await Task.sleep(for: step)
                guard !Task.isCancelled, let self else { return }
                sincePing += step
                if keepsRadioAwake { self.connection()?.sendKeepAlive() }
                guard sincePing >= Self.pingInterval else { continue }
                sincePing = .zero
                self.sendPing()
            }
        }
        tasks.pings = task
        lock.unlock()
    }

    private var keepsRadioAwake: Bool {
        isOnQuic && lock.withLock { path.reported == .lan }
    }

    func sendPing() {
        let ping = lock.withLock {
            liveness.pingLedger.record(now: SessionClock.nanoseconds())
        }
        // The payload is what makes the reply measurable. A Mac that does not echo it
        // answers empty, which the ledger reads as the oldest question still open.
        let payload = (try? MessageCodec.encode(PingPayload(sequence: ping.sequence))) ?? Data()
        connection()?.send(Frame(kind: .ping, payload: payload))
        // The same question on the datagram path: its answer says the route works while the control channel's says the stream does, and the two together tell a stuck stream from a dead route.
        if isOnQuic, lock.withLock({ mac.hello?.answersPathPings == true }) {
            connection()?.send(Frame(kind: .pathPing, payload: payload))
        }
    }

    static let quicMoveGrace: TimeInterval = 3

    /// Pings go every second, so a longer gap between replies is worth a line.
    static let replyGapWorthLogging: TimeInterval = 1.5

    static func answerGrace(roundTripMilliseconds: Double?) -> TimeInterval {
        guard let roundTripMilliseconds else { return 1.0 }
        return min(1.5, max(0.4, roundTripMilliseconds * 4 / 1000 + 0.2))
    }

    /// The median of the last few round trips: a single ping flickers, and a mean would let one stalled ping drag the figure up.
    func reportLatency(for frame: Frame) {
        let now = SessionClock.nanoseconds()
        let monotonic = Self.monotonicNow()

        let previousReplyAt = lock.withLock { liveness.lastReplyAt }
        // Paired with the Mac's line for a ping after a gap: one side logging a gap and the other not says which half of the round trip went missing.
        if let previousReplyAt, monotonic - previousReplyAt > Self.replyGapWorthLogging {
            clientSessionLog.notice("a reply from the Mac after \(String(format: "%.1f", monotonic - previousReplyAt), privacy: .public)s without one")
        }
        let reported = lock.withLock { () -> Double? in
            liveness.lastReplyAt = monotonic

            let sequence = (try? MessageCodec.decode(PingPayload.self, from: frame.payload))?.sequence
            guard let ping = liveness.pingLedger.answered(sequence: sequence) else { return nil }

            liveness.latency.add(
                Double(now - ping.sentAtNanoseconds) / 1_000_000,
                at: monotonic
            )
            return liveness.latency.reported
        }

        guard let reported else { return }
        emit(.latency(milliseconds: reported))
    }
}

extension ClientSession {
    // MARK: - Checking on request

    static let stoppedAnswering = "The Mac stopped answering. It may have moved networks, or the connection was interrupted."

    /// Fails the session unless the Mac answers within a few round trips, for when a session may look healthy with nothing under it (network just changed, app just resumed). The wait scales with the measured round trip so a same-Wi-Fi Mac is not made to wait out a relay-sized figure.
    public func verifyStillAnswering() {
        let askedAt = Self.monotonicNow()
        let (isReady, roundTrip) = lock.withLock { (lifecycle.isReady, liveness.roundTripMilliseconds) }
        guard isReady else { return }
        // A QUIC session first moves its connection to the new network (a relay route asked for, a path validated), which takes longer than a round trip.
        let onLANWithRelay = canCarryOntoRelay()
        let grace = onLANWithRelay ? CarryOverPolicy.answerAfterNetworkChange : isOnQuic ? Self.quicMoveGrace : Self.answerGrace(roundTripMilliseconds: roundTrip)
        prepareRelayRoute()
        sendPing()
        let check = Task { [weak self] in
            try? await Task.sleep(for: .seconds(grace))
            guard let self else { return }
            await failUnlessAnswered(since: askedAt, askingTwice: onLANWithRelay)
        }
        // One check at a time, the newest: each one left running kept pinging and could start a move of its own, and only a ping sent after the latest change says anything about it.
        keep(check, as: \.answerCheck)
    }

    private func failUnlessAnswered(since askedAt: TimeInterval, askingTwice: Bool) async {
        if askingTwice { await askOnceMore(since: askedAt) }
        var waited = false
        while isSilent(since: askedAt) {
            let now = Self.monotonicNow()
            let canCarry = canCarryOntoRelay()
            let startedAt = lock.withLock { relayMove.startedAt }
            guard CarryOverPolicy.afterSilentCheck(canCarry: canCarry, moveStartedAt: startedAt, alreadyWaited: waited, now: now) == .waitForMove else {
                clientSessionLog.error("no answer \(String(format: "%.1f", now - askedAt), privacy: .public)s after being asked; failing the session")
                fail(Self.stoppedAnswering, reason: .unresponsiveAfterCheck, cause: .hostUnresponsive)
                return
            }
            waited = true
            if canCarry { carryOverToRelay(trigger: .networkChange) }
            clientSessionLog.notice("no answer yet; \(canCarry ? "carrying the session onto the relay and giving the move" : "giving the move under way", privacy: .public) \(Int(CarryOverPolicy.moveWindow), privacy: .public)s")
            try? await Task.sleep(for: .seconds(CarryOverPolicy.moveWindow))
            guard isCurrentCheck else { return }
            sendPing()
            // After the move the answer comes through the relay, a few hundred milliseconds away, not across the room.
            try? await Task.sleep(for: .seconds(Self.quicMoveGrace))
        }
    }

    /// A LAN session's second ping after a network change: one late pong is a lost packet or a keyframe ahead of it, not a network that has gone.
    private func askOnceMore(since askedAt: TimeInterval) async {
        guard isSilent(since: askedAt) else { return }
        sendPing()
        try? await Task.sleep(for: .seconds(CarryOverPolicy.answerAfterNetworkChange))
    }

    /// False once the check was replaced or the session ended: a cancelled sleep returns at once, into whatever the session has become.
    private var isCurrentCheck: Bool {
        !Task.isCancelled && lock.withLock { lifecycle.isReady }
    }

    private func isSilent(since askedAt: TimeInterval) -> Bool {
        !Task.isCancelled && lock.withLock { lifecycle.isReady && (liveness.lastReplyAt ?? 0) < askedAt }
    }

    /// For a session whose network has gone: there is nothing to ask, so waiting out a ping would only delay the redial.
    public func abandonBecauseNetworkLeft() {
        // A dial still under way is left to its own deadline.
        guard lock.withLock({ lifecycle.hasReachedTheMac }) else { return }
        fail("The network this connection used is gone.", reason: .unresponsiveAfterCheck, cause: .hostUnresponsive)
    }
}

extension ClientSession {
    // MARK: - The silence watchdog

    /// Ends a session the network has stopped carrying without saying so: after a network change nothing fails, and the picture stays on its last frame. A session that recovers within the window is left alone.
    /// A backgrounded app is frozen by iOS with its sockets open, and the first check after it runs again would read that time as silence. Ping instead, and judge by the answer.
    func failIfControlHasGoneQuiet() {
        let now = Self.monotonicNow()
        let moveUnderway = lock.withLock { path.mover }?.isMovingToRelay ?? false
        lock.lock()
        // A tick already under way when the session ends decides nothing.
        guard lifecycle.isReady else { lock.unlock(); return }
        let previousCheckAt = liveness.lastSilenceCheckAt
        // A picture or a path pong both prove the Mac is sending to this phone; the path pong also on a still screen, where no picture comes.
        let routeAnsweredAt = [picture.lastArrivedAt, liveness.lastPathReplyAt].compactMap { $0 }.max()
        let verdict = Self.controlSilence.judge(
            isReady: true,
            readyAt: liveness.readyAt,
            lastReplyAt: liveness.lastReplyAt,
            restartedAt: liveness.silenceRestartedAt,
            previousCheckAt: previousCheckAt,
            lastPictureAt: routeAnsweredAt,
            moveUnderway: moveUnderway,
            now: now
        )
        liveness.lastSilenceCheckAt = now
        if verdict == .resumedFromFreeze { liveness.silenceRestartedAt = now }
        let silentSince = liveness.lastReplyAt ?? liveness.readyAt
        // Pong delays behind a keyframe burst are not a dead link while pictures keep arriving; showing Reconnecting or moving to the relay then was a false alarm.
        let routeAnswering = routeAnsweredAt.map { now - $0 < ControlSilence.stallAfter } ?? false
        let quietFor = silentSince.map { now - $0 } ?? 0
        let stalled = ControlSilence.showsStall(routeAnswering: routeAnswering, quietFor: quietFor) && Self.controlSilence.isStalled(isReady: true, readyAt: liveness.readyAt, lastReplyAt: liveness.lastReplyAt, restartedAt: liveness.silenceRestartedAt, now: now)
        let moveWentUnanswered = CarryOverPolicy.moveWentUnanswered(movedAt: relayMove.carriedOntoRelayAt, restartedAt: liveness.silenceRestartedAt, lastReplyAt: liveness.lastReplyAt, now: now)
            || CarryOverPolicy.moveWentUnanswered(movedAt: relayMove.movedOffRelayAt, restartedAt: liveness.silenceRestartedAt, lastReplyAt: liveness.lastReplyAt, now: now, after: CarryOverPolicy.answerAfterDirectMove)
        let stallChanged = stalled != liveness.reportedStall
        liveness.reportedStall = stalled
        let followed = HandoverReport.macFollowed(movedAt: relayMove.carriedOntoRelayAt, lastReplyAt: liveness.lastReplyAt)
        let handover = followed ? settleHandoverLocked(.followed, now: now) : moveWentUnanswered ? settleHandoverLocked(.unanswered, now: now) : nil
        let routeAnsweredAgo = liveness.lastPathReplyAt.map { now - $0 }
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
            let route = routeAnsweredAgo.map { "the route answered \(String(format: "%.1f", $0))s ago" } ?? "no path pong"
            clientSessionLog.error("the control channel has not answered for \(Int(now - silentSince), privacy: .public)s (\(route, privacy: .public)); failing the session")
            fail(Self.stoppedAnswering, reason: .unresponsive, cause: .hostUnresponsive)
        }
    }
}
