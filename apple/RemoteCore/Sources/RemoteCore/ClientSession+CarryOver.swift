import Foundation
import os

extension ClientSession {
    /// A QUIC session on the LAN that the relay may take: one that began on the relay already has a mover.
    func canCarryOntoRelay() -> Bool {
        guard isOnQuic else { return false }
        return lock.withLock { quicDirectPath == nil && _relayAccess != nil && state == .ready }
    }

    /// Asks for the relay allocation now, at the first sign the network is moving, and holds it unbound: the relay charges only once both ends use a route, so this costs no relay time, and a carry-over then skips the signalling round trip.
    func prepareRelayRoute() {
        guard canCarryOntoRelay() else { return }
        let now = Self.monotonicNow()
        let access = lock.withLock { () -> RelayAccess? in
            guard !preparingRelay, preparedRelay.map({ !CarryOverPolicy.isFresh(preparedAt: $0.at, now: now) }) ?? true else { return nil }
            preparingRelay = true
            return _relayAccess
        }
        guard let access else { return }
        Task { [weak self] in
            guard let self else { return }
            defer { lock.withLock { preparingRelay = false } }
            do {
                let allocation = try await requestRelayAllocation(access)
                lock.withLock { preparedRelay = (allocation, Self.monotonicNow()) }
                clientSessionLog.notice("a relay route is ready in case the network goes")
            } catch {
                clientSessionLog.error("could not prepare a relay route: \(String(describing: error), privacy: .public)")
            }
        }
    }

    /// From the silence watchdog: a LAN session that has stopped hearing the Mac moves now, without waiting for iOS to report the Wi-Fi gone or for a check to time out.
    func carryOverIfSilent(silentFor: TimeInterval?, now: TimeInterval) {
        guard canCarryOntoRelay() else { return }
        let startedAt = lock.withLock { moveStartedAt }
        guard CarryOverPolicy.shouldCarry(canCarry: true, moveStartedAt: startedAt, silentFor: silentFor, now: now) else { return }
        clientSessionLog.notice("the LAN has been silent for \(String(format: "%.1f", silentFor ?? 0), privacy: .public)s; carrying the session onto the relay")
        carryOverToRelay(trigger: .silence)
    }

    /// The phone left the network the session's path was on: moves the connection onto a relay route to the same Mac, with no new handshake. Without relay access the session is left to its liveness checks.
    /// `trigger` is what the move is reported as; nil for a route renewal inside a move already under way.
    func carryOverToRelay(trigger: HandoverReport.Trigger?) {
        guard let connection = connection(), connection.isQuic else { return }
        let now = Self.monotonicNow()
        let (access, prepared, raisesStall) = lock.withLock { () -> (RelayAccess?, RelaySession?, Bool) in
            guard !carryingOver, let access = _relayAccess else { return (nil, nil, false) }
            carryingOver = true
            reportedPath = CarryOverPolicy.pathWhenMoveStarts(reported: reportedPath, dialled: dialledPath, hasMover: quicDirectPath != nil)
            moveStartedAt = now
            let prepared = preparedRelay.flatMap { CarryOverPolicy.isFresh(preparedAt: $0.at, now: now) ? $0.session : nil }
            if let trigger, pendingHandover == nil, reportedPath != .relay {
                pendingHandover = HandoverReport.Pending(trigger: trigger, startedAt: now, usedPreparedRoute: prepared != nil)
            }
            // The move is a new path to judge: the silence that caused it must not end the session before the move has had its turn.
            silenceRestartedAt = now
            preparedRelay = nil
            let raisesStall = CarryOverPolicy.raisesStallAsMoveStarts(isReportedMove: trigger != nil, alreadyStalled: reportedStall)
            if raisesStall { reportedStall = true }
            return (access, prepared, raisesStall)
        }
        if raisesStall { emit(.linkStalled(true)) }
        guard let access else { return }
        Task { [weak self] in
            guard let self else { return }
            defer { lock.withLock { carryingOver = false } }
            let allocation: RelaySession
            if let prepared {
                allocation = prepared
            } else {
                do {
                    allocation = try await requestRelayAllocation(access)
                } catch {
                    clientSessionLog.error("could not carry the session onto the relay: \(String(describing: error), privacy: .public)")
                    // A spent allowance stays spent for the session; asked again it was refused every half second until the session failed.
                    if let refusal = error as? RelaySignallingError, case .refused(let code, _) = refusal, code == "quotaExceeded" {
                        lock.withLock { _relayAccess = nil }
                    }
                    endMove(startedAt: now)
                    if let report = lock.withLock({ settleHandoverLocked(.noRoute, now: Self.monotonicNow(), error: error) }) { emit(.handover(report)) }
                    return
                }
            }
            guard self.connection() === connection else {
                endMove(startedAt: now)
                return
            }
            lock.withLock { relaySession = allocation }
            if let remaining = allocation.remainingSeconds { emit(.relayRemaining(seconds: remaining)) }
            clientSessionLog.notice("carrying the session onto the relay\(prepared == nil ? "" : " on the prepared route", privacy: .public)")
            startQuicDirectPath(on: connection, relay: allocation, startsOnRelay: false)
        }
    }

    /// Ends the move's report, if one is open. Call with `lock` held and emit the result after releasing it.
    func settleHandoverLocked(_ outcome: HandoverReport.Outcome, now: TimeInterval, error: Error? = nil) -> HandoverReport? {
        guard let pending = pendingHandover else { return nil }
        pendingHandover = nil
        return HandoverReport(pending, outcome: outcome, now: now, error: error)
    }

    /// A move that never reached the relay must not keep shielding the session from its silence checks, nor block the next one.
    private func endMove(startedAt: TimeInterval) {
        lock.withLock { if moveStartedAt == startedAt { moveStartedAt = nil } }
    }

    private func requestRelayAllocation(_ access: RelayAccess) async throws -> RelaySession {
        let proof = try? RelayDeviceProof.makeClientProof(clientID: clientID, identity: identity)
        return try await relayRoutes.requestSession(access.hostID, clientID, access.entitlement, proof)
    }
}
