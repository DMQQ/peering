import Foundation
import os

extension ClientSession {
    static let pingInterval: Duration = .seconds(1)

    /// A phone's Wi-Fi radio dozes between packets, and a ping a second is just often enough to pay the wake-up each time: the log showed 30 to 230 ms on an idle LAN session where a streaming one answered in 10. A packet every 150 ms keeps it awake. Only on the LAN, where it costs nothing but battery.
    static let lanKeepAliveInterval: Duration = .milliseconds(150)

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
        let ping = lock.withLock { liveness.pingSent(at: SessionClock.now) }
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

    static func answerGrace(roundTripMilliseconds: Double?) -> TimeInterval {
        guard let roundTripMilliseconds else { return 1.0 }
        return min(1.5, max(0.4, roundTripMilliseconds * 4 / 1000 + 0.2))
    }

    /// The median of the last few round trips: a single ping flickers, and a mean would let one stalled ping drag the figure up.
    func reportLatency(for frame: Frame) {
        let now = SessionClock.now
        let sequence = (try? MessageCodec.decode(PingPayload.self, from: frame.payload))?.sequence
        let answer = lock.withLock { liveness.pongArrived(sequence: sequence, at: now) }
        // Paired with the Mac's line for a ping after a gap: one side logging a gap and the other not says which half of the round trip went missing.
        if let gap = answer.afterGap {
            clientSessionLog.notice("a reply from the Mac after \(String(format: "%.1f", gap.seconds), privacy: .public)s without one")
        }
        guard let reported = answer.roundTripMilliseconds else { return }
        emit(.latency(milliseconds: reported))
    }

    /// When the Mac last answered a ping, in ``SessionClock`` seconds, for the rules that still count in them. Call with `lock` held.
    var lastReplySecondsLocked: TimeInterval? {
        liveness.lastReplyAt.map(SessionClock.seconds(at:))
    }
}

extension ClientSession {
    // MARK: - Checking on request

    static let stoppedAnswering = "The Mac stopped answering. It may have moved networks, or the connection was interrupted."

    /// Fails the session unless the Mac answers within a few round trips, for when a session may look healthy with nothing under it (network just changed, app just resumed). The wait scales with the measured round trip so a same-Wi-Fi Mac is not made to wait out a relay-sized figure.
    /// - Parameter afterAppReturn: the app was away. A Mac that dropped the session meanwhile ignores its packets, so silence is met with a redial and not with a move onto the relay.
    public func verifyStillAnswering(afterAppReturn: Bool = false) {
        let askedAt = SessionClock.now
        let (isReady, roundTrip, isReturn) = lock.withLock { () -> (Bool, Double?, Bool) in
            if afterAppReturn, lifecycle.isReady { liveness.appReturned() }
            return (lifecycle.isReady, liveness.roundTripMilliseconds, liveness.awaitsAnswerAfterReturn)
        }
        guard isReady else { return }
        // A QUIC session first moves its connection to the new network (a relay route asked for, a path validated), which takes longer than a round trip.
        let onLANWithRelay = !isReturn && canCarryOntoRelay()
        let grace = isReturn || onLANWithRelay ? CarryOverPolicy.answerAfterNetworkChange(roundTripMilliseconds: roundTrip) : isOnQuic ? Self.quicMoveGrace : Self.answerGrace(roundTripMilliseconds: roundTrip)
        if !isReturn { prepareRelayRoute() }
        sendPing()
        let check = Task { [weak self] in
            try? await Task.sleep(for: .seconds(grace))
            guard let self else { return }
            await failUnlessAnswered(since: askedAt, askingAgainAfter: isReturn || onLANWithRelay ? grace : nil, mayMove: !isReturn)
        }
        // One check at a time, the newest: each one left running kept pinging and could start a move of its own, and only a ping sent after the latest change says anything about it.
        keep(check, as: \.answerCheck)
    }

    private func failUnlessAnswered(since askedAt: ControlLiveness.Instant, askingAgainAfter secondWait: TimeInterval?, mayMove: Bool) async {
        if let secondWait { await askOnceMore(since: askedAt, waiting: secondWait) }
        var waited = false
        while isSilent(since: askedAt) {
            let now = Self.monotonicNow()
            let canCarry = canCarryOntoRelay()
            let startedAt = lock.withLock { relayMove.startedAt }
            guard mayMove, CarryOverPolicy.afterSilentCheck(canCarry: canCarry, moveStartedAt: startedAt, alreadyWaited: waited, now: now) == .waitForMove else {
                clientSessionLog.error("no answer \(String(format: "%.1f", now - SessionClock.seconds(at: askedAt)), privacy: .public)s after being asked; failing the session")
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

    /// A second ping, after a network change on the LAN or the app's return: one late pong is a lost packet or a keyframe ahead of it, not a network that has gone.
    private func askOnceMore(since askedAt: ControlLiveness.Instant, waiting wait: TimeInterval) async {
        guard isSilent(since: askedAt) else { return }
        sendPing()
        try? await Task.sleep(for: .seconds(wait))
    }

    /// False once the check was replaced or the session ended: a cancelled sleep returns at once, into whatever the session has become.
    private var isCurrentCheck: Bool {
        !Task.isCancelled && lock.withLock { lifecycle.isReady }
    }

    private func isSilent(since askedAt: ControlLiveness.Instant) -> Bool {
        !Task.isCancelled && lock.withLock { lifecycle.isReady && !liveness.hasAnswered(since: askedAt) }
    }

    /// For a session whose network has gone: there is nothing to ask, so waiting out a ping would only delay the redial.
    public func abandonBecauseNetworkLeft() {
        // A dial still under way is left to its own deadline.
        guard lock.withLock({ lifecycle.hasReachedTheMac }) else { return }
        fail("The network this connection used is gone.", reason: .unresponsiveAfterCheck, cause: .hostUnresponsive)
    }
}
