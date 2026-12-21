import CryptoKit
import Crypto
import Foundation
import Network
import Security
import os

extension ClientSession {
    static let pingInterval: Duration = .seconds(1)

    /// A phone's Wi-Fi radio dozes between packets, and a ping a second is just often enough to pay the wake-up each time: the log showed 30 to 230 ms on an idle LAN session where a streaming one answered in 10. A packet every 150 ms keeps it awake. Only on the LAN, where it costs nothing but battery.
    static let lanKeepAliveInterval: Duration = .milliseconds(150)

    /// How long a round trip stays in the reported figure: a duration, not a count, so one bad round trip does not own it.
    static let latencyWindow: TimeInterval = 10

    func startPinging() {
        lock.lock()
        guard pingTask == nil else { lock.unlock(); return }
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
        pingTask = task
        lock.unlock()
    }

    private var keepsRadioAwake: Bool {
        isOnQuic && lock.withLock { reportedPath == .lan }
    }

    func sendPing() {
        let ping = lock.withLock {
            pingLedger.record(now: SessionClock.nanoseconds())
        }
        // The payload is what makes the reply measurable. A Mac that does not echo it
        // answers empty, which the ledger reads as the oldest question still open.
        let payload = (try? MessageCodec.encode(PingPayload(sequence: ping.sequence))) ?? Data()
        connection()?.send(Frame(kind: .ping, payload: payload))
        // The same question on the datagram path: its answer says the route works while the control channel's says the stream does, and the two together tell a stuck stream from a dead route.
        if isOnQuic, lock.withLock({ _serverHello?.answersPathPings == true }) {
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

        let previousReplyAt = lock.withLock { lastControlReplyAt }
        // Paired with the Mac's line for a ping after a gap: one side logging a gap and the other not says which half of the round trip went missing.
        if let previousReplyAt, monotonic - previousReplyAt > Self.replyGapWorthLogging {
            clientSessionLog.notice("a reply from the Mac after \(String(format: "%.1f", monotonic - previousReplyAt), privacy: .public)s without one")
        }
        let reported = lock.withLock { () -> Double? in
            // A pong is the only proof the control channel works; the fallback asks before moving the picture onto it.
            lastControlReplyAt = monotonic

            let sequence = (try? MessageCodec.decode(PingPayload.self, from: frame.payload))?.sequence
            guard let ping = pingLedger.answered(sequence: sequence) else { return nil }

            latency.add(
                Double(now - ping.sentAtNanoseconds) / 1_000_000,
                at: monotonic
            )
            return latency.reported
        }

        guard let reported else { return }
        emit(.latency(milliseconds: reported))
    }
}

extension ClientSession {
    // MARK: - Liveness

    static let stoppedAnswering = "The Mac stopped answering. It may have moved networks, or the connection was interrupted."

    /// Fails the session unless the Mac answers within a few round trips, for when a session may look healthy with nothing under it (network just changed, app just resumed). The wait scales with the measured round trip so a same-Wi-Fi Mac is not made to wait out a relay-sized figure.
    public func verifyStillAnswering() {
        let askedAt = Self.monotonicNow()
        let (isReady, roundTrip) = lock.withLock { (state == .ready, latency.reported) }
        guard isReady else { return }
        // A QUIC session first moves its connection to the new network (a relay route asked for, a path validated), which takes longer than a round trip.
        let onLANWithRelay = canCarryOntoRelay()
        let grace = onLANWithRelay ? CarryOverPolicy.answerAfterNetworkChange : isOnQuic ? Self.quicMoveGrace : Self.answerGrace(roundTripMilliseconds: roundTrip)
        prepareRelayRoute()
        sendPing()
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(grace))
            guard let self else { return }
            if onLANWithRelay { await self.askOnceMore(since: askedAt) }
            var waited = false
            while self.isSilent(since: askedAt) {
                let now = Self.monotonicNow()
                let canCarry = self.canCarryOntoRelay()
                let startedAt = self.lock.withLock { self.moveStartedAt }
                guard CarryOverPolicy.afterSilentCheck(canCarry: canCarry, moveStartedAt: startedAt, alreadyWaited: waited, now: now) == .waitForMove else {
                    clientSessionLog.error("no answer \(String(format: "%.1f", now - askedAt), privacy: .public)s after being asked; failing the session")
                    self.fail(Self.stoppedAnswering, reason: .unresponsiveAfterCheck, cause: .hostUnresponsive)
                    return
                }
                waited = true
                if canCarry { self.carryOverToRelay(trigger: .networkChange) }
                clientSessionLog.notice("no answer yet; \(canCarry ? "carrying the session onto the relay and giving the move" : "giving the move under way", privacy: .public) \(Int(CarryOverPolicy.moveWindow), privacy: .public)s")
                try? await Task.sleep(for: .seconds(CarryOverPolicy.moveWindow))
                self.sendPing()
                // After the move the answer comes through the relay, a few hundred milliseconds away, not across the room.
                try? await Task.sleep(for: .seconds(Self.quicMoveGrace))
            }
        }
    }

    /// A LAN session's second ping after a network change: one late pong is a lost packet or a keyframe ahead of it, not a network that has gone.
    private func askOnceMore(since askedAt: TimeInterval) async {
        guard isSilent(since: askedAt) else { return }
        sendPing()
        try? await Task.sleep(for: .seconds(CarryOverPolicy.answerAfterNetworkChange))
    }

    private func isSilent(since askedAt: TimeInterval) -> Bool {
        lock.withLock { state == .ready && (lastControlReplyAt ?? 0) < askedAt }
    }

    /// For a session whose network has gone: there is nothing to ask, so waiting out a ping would only delay the redial.
    public func abandonBecauseNetworkLeft() {
        // The path monitor can report after the person hung up; failing then put a failure card over a session they ended.
        guard lock.withLock({ state != .idle }) else { return }
        fail("The network this connection used is gone.", reason: .unresponsiveAfterCheck, cause: .hostUnresponsive)
    }
}
