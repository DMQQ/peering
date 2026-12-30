import Foundation
import os

extension ClientSession {
    /// A LAN session's move onto the relay: the route asked for ahead of it, the move under way, and when its paths landed.
    struct RelayMove {
        /// Set while a move is under way, so a second network change does not start another.
        fileprivate(set) var isCarryingOver = false
        /// When the last carry-over began; a move in progress gets a window before silence counts against the session.
        fileprivate(set) var startedAt: TimeInterval?
        /// When a carry-over's path onto the relay validated. See ``CarryOverPolicy/moveWentUnanswered(movedAt:restartedAt:lastReplyAt:now:)``.
        fileprivate(set) var carriedOntoRelayAt: TimeInterval?
        /// The wait for the Mac's reply after the last move it has to answer.
        fileprivate(set) var watch = CarryOverPolicy.MoveWatch()
        /// A carry-over not yet reported. See ``HandoverReport``.
        fileprivate var pendingHandover: HandoverReport.Pending?
        /// A relay allocation asked for ahead of a carry-over and not bound yet. See ``prepareRelayRoute()``.
        fileprivate(set) var prepared: (session: RelaySession, at: TimeInterval)?
        fileprivate var isPreparing = false
    }

    /// A QUIC session on the LAN that the relay may take: one that began on the relay already has a mover.
    func canCarryOntoRelay() -> Bool {
        guard isOnQuic else { return false }
        return lock.withLock { path.mover == nil && options.relayAccess != nil && lifecycle.isReady }
    }

    /// Asks for the relay allocation now, at the first sign the network is moving, and holds it unbound: the relay charges only once both ends use a route, so this costs no relay time, and a carry-over then skips the signalling round trip.
    func prepareRelayRoute() {
        guard canCarryOntoRelay() else { return }
        let now = Self.monotonicNow()
        let access = lock.withLock { () -> RelayAccess? in
            guard !relayMove.isPreparing, relayMove.prepared.map({ !CarryOverPolicy.isFresh(preparedAt: $0.at, now: now) }) ?? true,
                  let access = options.relayAccess else { return nil }
            relayMove.isPreparing = true
            return access
        }
        guard let access else { return }
        let preparation = Task { [weak self] in
            guard let self else { return }
            let answer: Result<RelaySession, any Error>
            do { answer = .success(try await requestRelayAllocation(access)) } catch { answer = .failure(error) }
            // The session can end while the relay is asked: a route that arrives afterwards is nobody's.
            let isCurrent = lock.withLock { () -> Bool in
                guard lifecycle.isReady else { return false }
                relayMove.isPreparing = false
                if case .success(let allocation) = answer { relayMove.prepared = (allocation, Self.monotonicNow()) }
                return true
            }
            guard isCurrent else { return }
            switch answer {
            case .success: clientSessionLog.notice("a relay route is ready in case the network goes")
            case .failure(let error): clientSessionLog.error("could not prepare a relay route: \(String(describing: error), privacy: .public)")
            }
        }
        keep(preparation, as: \.relayPreparation)
    }

    /// From the silence watchdog: a session whose dialled path has stopped carrying the Mac's answers moves now, without waiting for iOS to report the network gone or for a check to time out.
    func carryOverIfSilent(silentFor: TimeInterval?, now: TimeInterval, evidence: CarryOverPolicy.PathEvidence = CarryOverPolicy.PathEvidence()) {
        guard canCarryOntoRelay() else { return }
        let (startedAt, dialled, isReturning) = lock.withLock { (relayMove.startedAt, dial.path, liveness.awaitsAnswerAfterReturn) }
        // The silence is the time the app was away, and ``verifyStillAnswering(afterAppReturn:)`` is already asking.
        guard !isReturning else { return }
        guard !CarryOverPolicy.isMoving(startedAt: startedAt, now: now), let reason = CarryOverPolicy.carryReason(silentFor: silentFor, evidence: evidence) else { return }
        let fault = reason == .gone ? "delivered nothing" : "left pings unanswered though its packets arrive"
        clientSessionLog.notice("the \(dialled.rawValue, privacy: .public) path has \(fault, privacy: .public) for \(String(format: "%.1f", silentFor ?? 0), privacy: .public)s; carrying the session onto the relay")
        carryOverToRelay(trigger: .silence)
    }

    /// The phone left the network the session's path was on: moves the connection onto a relay route to the same Mac, with no new handshake. Without relay access the session is left to its liveness checks.
    /// `trigger` is what the move is reported as; nil for a route renewal inside a move already under way.
    func carryOverToRelay(trigger: HandoverReport.Trigger?) {
        guard let connection = connection(), connection.isQuic else { return }
        let now = Self.monotonicNow()
        let (access, prepared, raisesStall, cause) = lock.withLock { () -> (RelayAccess?, RelaySession?, Bool, HandoverReport.Trigger?) in
            guard !relayMove.isCarryingOver, let access = options.relayAccess else { return (nil, nil, false, nil) }
            relayMove.isCarryingOver = true
            path.moveStarts(dialled: dial.path)
            relayMove.startedAt = now
            let prepared = relayMove.prepared.flatMap { CarryOverPolicy.isFresh(preparedAt: $0.at, now: now) ? $0.session : nil }
            if let trigger, relayMove.pendingHandover == nil, path.reported != .relay {
                relayMove.pendingHandover = HandoverReport.Pending(trigger: trigger, startedAt: now, usedPreparedRoute: prepared != nil)
            }
            liveness.pathMoved(at: SessionClock.instant(atSeconds: now))
            relayMove.prepared = nil
            // A route renewal inside a move is still the move that was started for that reason.
            return (access, prepared, liveness.raisesStallAsMoveStarts(isReportedMove: trigger != nil), trigger ?? relayMove.pendingHandover?.trigger)
        }
        if raisesStall { emit(.linkStalled(true)) }
        guard let access else { return }
        // The path being left failed the session, as opposed to a precaution on a network change: the mover holds the session on the relay for it.
        let leftSilent = cause == .silence || cause == .networkChange
        let move = Task { [weak self] in
            guard let self else { return }
            await carryOver(connection, access: access, prepared: prepared, startedAt: now, leftSilent: leftSilent)
        }
        keep(move, as: \.carryOver)
    }

    /// The waiting half of ``carryOverToRelay(trigger:)``. The session can end while the relay is asked, so everything after the wait is written only if `connection` is still the session's.
    private func carryOver(_ connection: ClientConnection, access: RelayAccess, prepared: RelaySession?, startedAt: TimeInterval, leftSilent: Bool) async {
        defer { lock.withLock { if control === connection { relayMove.isCarryingOver = false } } }
        let allocation: RelaySession
        if let prepared {
            allocation = prepared
        } else {
            do {
                allocation = try await requestRelayAllocation(access)
            } catch {
                clientSessionLog.error("could not carry the session onto the relay: \(String(describing: error), privacy: .public)")
                carryOverFoundNoRoute(error, on: connection, startedAt: startedAt)
                return
            }
        }
        guard isLive(connection) else {
            endMove(startedAt: startedAt)
            return
        }
        if let remaining = allocation.remainingSeconds { emit(.relayRemaining(seconds: remaining)) }
        clientSessionLog.notice("carrying the session onto the relay\(prepared == nil ? "" : " on the prepared route", privacy: .public)")
        startQuicDirectPath(on: connection, relay: allocation, startsOnRelay: false, leftSilent: leftSilent)
    }

    private func carryOverFoundNoRoute(_ error: any Error, on connection: ClientConnection, startedAt: TimeInterval) {
        let report = lock.withLock { () -> HandoverReport? in
            guard control === connection else { return nil }
            if let refusal = error as? RelaySignallingError, case .refused(let code, _) = refusal, code == .quotaExceeded { options.relayAllowanceSpent() }
            if relayMove.startedAt == startedAt { relayMove.startedAt = nil }
            return settleHandoverLocked(.noRoute, now: Self.monotonicNow(), error: error)
        }
        if let report { emit(.handover(report)) }
    }

    /// Ends the move's report, if one is open. Call with `lock` held and emit the result after releasing it.
    func settleHandoverLocked(_ outcome: HandoverReport.Outcome, now: TimeInterval, error: Error? = nil) -> HandoverReport? {
        guard let pending = relayMove.pendingHandover else { return nil }
        relayMove.pendingHandover = nil
        return HandoverReport(pending, outcome: outcome, now: now, error: error)
    }

    /// The path moved from `previous` to `path`: stamps what the silence watchdog and the move's report judge the new one by. Call with `lock` held.
    func notePathMoveLocked(from previous: PathKind, to path: PathKind) {
        let now = Self.monotonicNow()
        let wasAwaitingReply = relayMove.watch.isAwaitingReply(lastReplyAt: lastReplySecondsLocked)
        // Only a move off the LAN or off the path dialled: a direct path falling back to a relay route the Mac already uses is not one it has to follow.
        let isCarryOver = path == .relay && (previous == .lan || previous == dial.path) && CarryOverPolicy.isMoving(startedAt: relayMove.startedAt, now: now)
        if isCarryOver { relayMove.carriedOntoRelayAt = now }
        // A move back to the relay is a new path to judge, and so is one made before the Mac answered the last: the silence that caused it, or the ping lost in the switch, is not a reason to end the session before the move has had its turn.
        if path == .relay || wasAwaitingReply { liveness.pathMoved(at: SessionClock.instant(atSeconds: now)) }
        relayMove.watch.moved(
            ontoRelay: path == .relay, arms: isCarryOver || (previous == .relay && path != .relay),
            began: isCarryOver ? relayMove.startedAt : nil, lastReplyAt: lastReplySecondsLocked, now: now
        )
    }

    /// A move that never reached the relay must not keep shielding the session from its silence checks, nor block the next one.
    private func endMove(startedAt: TimeInterval) {
        lock.withLock { if relayMove.startedAt == startedAt { relayMove.startedAt = nil } }
    }

    private func requestRelayAllocation(_ access: RelayAccess) async throws -> RelaySession {
        let proof = try? RelayDeviceProof.makeClientProof(clientID: clientID, identity: identity)
        return try await relayRoutes.requestSession(access.hostID, clientID, access.entitlement, proof)
    }
}
