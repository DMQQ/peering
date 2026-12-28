import Foundation
import os

extension ClientSession {
    /// What one tick of the silence watchdog decided under `lock`, to be acted on once it is released.
    private struct SilenceTick {
        let actions: [ControlLiveness.Action]
        let evidence: CarryOverPolicy.PathEvidence
        let handover: HandoverReport?
        /// The path the connection is on when a move went unanswered, nil when none did.
        let unansweredMoveOnto: PathKind?
    }

    /// What the transport says about the path, read before `lock` is taken: the link and the mover have locks of their own.
    private struct TransportReading {
        let moveUnderway: Bool
        let heardAt: TimeInterval?
        let roundTrip: TimeInterval?
    }

    /// Ends a session the network has stopped carrying without saying so: after a network change nothing fails, and the picture stays on its last frame. A session that recovers within the window is left alone.
    /// A backgrounded app is frozen by iOS with its sockets open, and the first check after it runs again would read that time as silence. Ping instead, and judge by the answer.
    func failIfControlHasGoneQuiet() {
        let now = Self.monotonicNow()
        let transport = readTransport()
        // A tick already under way when the session ends decides nothing.
        guard let tick = lock.withLock({ silenceTickLocked(transport, now: now) }) else { return }
        for case .reportStall(let stalled) in tick.actions { emit(.linkStalled(stalled)) }
        if let handover = tick.handover { emit(.handover(handover)) }
        for case .considerLeavingPath(let quietFor) in tick.actions { carryOverIfSilent(silentFor: quietFor?.seconds, now: now, evidence: tick.evidence) }
        if let path = tick.unansweredMoveOnto {
            let delivering = tick.evidence.transportQuietFor.map { $0 < CarryOverPolicy.answerAfterMove } ?? false
            clientSessionLog.error("the move onto the \(path.rawValue, privacy: .public) path has had no answer from the Mac\(delivering ? " though its packets arrive" : "", privacy: .public); redialling instead")
            fail(Self.stoppedAnswering, reason: .unresponsive, cause: .hostUnresponsive)
            return
        }
        tick.actions.forEach(conclude)
    }

    private func readTransport() -> TransportReading {
        let mover = lock.withLock { path.mover }
        let link = connection()?.quic
        return TransportReading(moveUnderway: mover?.isMovingToRelay ?? false, heardAt: link?.lastHeardAt, roundTrip: link?.pathSample?.roundTrip.seconds)
    }

    /// Call with `lock` held.
    private func silenceTickLocked(_ transport: TransportReading, now: TimeInterval) -> SilenceTick? {
        guard lifecycle.isReady else { return nil }
        let instant = SessionClock.instant(atSeconds: now)
        let actions = liveness.check(now: instant, lastPictureAt: picture.lastArrivedAt.map(SessionClock.instant(atSeconds:)), moveUnderway: transport.moveUnderway)
        // The slower of the two measures: a pong that needed a retransmission is how long this path takes to answer.
        let roundTrip = [liveness.roundTripMilliseconds.map { $0 / 1000 }, transport.roundTrip].compactMap { $0 }.max()
        let evidence = CarryOverPolicy.PathEvidence(
            transportQuietFor: transport.heardAt.map { max(0, now - $0) }, roundTrip: roundTrip, settledFor: liveness.readyAt.map { (instant - $0).seconds }
        )
        let restartedAt = liveness.silenceRestartedAt.map(SessionClock.seconds(at:))
        let moveWentUnanswered = relayMove.watch.wentUnanswered(restartedAt: restartedAt, lastReplyAt: lastReplySecondsLocked, evidence: evidence, now: now)
        let followed = HandoverReport.macFollowed(movedAt: relayMove.carriedOntoRelayAt, lastReplyAt: lastReplySecondsLocked)
        let handover = followed ? settleHandoverLocked(.followed, now: now) : moveWentUnanswered ? settleHandoverLocked(.unanswered, now: now) : nil
        return SilenceTick(actions: actions, evidence: evidence, handover: handover, unansweredMoveOnto: moveWentUnanswered ? path.reported : nil)
    }

    /// The end of a look: what the silence itself came to, once the screen and the path have had their word.
    private func conclude(_ action: ControlLiveness.Action) {
        switch action {
        case .reportStall, .considerLeavingPath:
            return
        case .sendPing(let sinceLastCheck):
            clientSessionLog.notice("the app was not running for \(Int(sinceLastCheck.seconds), privacy: .public)s; asking the Mac instead of judging by the silence")
            sendPing()
        case .declareDead(let quietFor, let routeAnsweredAgo):
            let route = routeAnsweredAgo.map { "the route answered \(String(format: "%.1f", $0.seconds))s ago" } ?? "no path pong"
            clientSessionLog.error("the control channel has not answered for \(Int(quietFor.seconds), privacy: .public)s (\(route, privacy: .public)); failing the session")
            fail(Self.stoppedAnswering, reason: .unresponsive, cause: .hostUnresponsive)
        }
    }
}
