import Foundation
import os

/// What a session needs to ask the relay for a route to its Mac mid-session.
public struct RelayAccess: Sendable {
    public let hostID: String
    public let entitlement: RelayEntitlement

    public init(hostID: String, entitlement: RelayEntitlement) {
        self.hostID = hostID
        self.entitlement = entitlement
    }
}

extension ClientSession {
    /// Which way the session's packets go: the mover that changes it, what each end has told the other of its addresses, and what the owner was last told.
    struct PathState {
        /// The QUIC session's path mover, for the Mac's address announcements.
        fileprivate(set) var mover: QuicDirectPath?
        /// Where the Mac said it can be reached on its own network, kept for a mover started later (a session carried onto the relay).
        fileprivate var announced: DirectCandidates?
        /// The Mac's addresses when they arrived mid-handshake, held until the session is ready. See ``handleDirectCandidates(_:)``.
        fileprivate var heldUntilReady: DirectCandidates?
        /// What this phone last told the Mac about its own addresses.
        fileprivate var sentCandidates: [String]?
        /// Bumped by ``restartDirectPath()``; the probe loop restarts its schedule when it sees a new value.
        fileprivate var restarts = 0
        /// The last path reported to the owner. Seeded with `.relay` since every session starts there.
        fileprivate(set) var reported: PathKind = .relay
        fileprivate var reportedDirectPath: DirectPath = .notTried

        /// Makes the addresses held since the handshake the announced ones and hands them back. Called in the step that makes the session ready: in one of its own, a disconnect could come between the two.
        mutating func releaseHeldCandidates() -> DirectCandidates? {
            defer { heldUntilReady = nil }
            if let heldUntilReady { announced = heldUntilReady }
            return heldUntilReady
        }

        /// See ``CarryOverPolicy/pathWhenMoveStarts(reported:dialled:hasMover:)``.
        mutating func moveStarts(dialled: PathKind) {
            reported = CarryOverPolicy.pathWhenMoveStarts(reported: reported, dialled: dialled, hasMover: mover != nil)
        }

        /// The mover holds the connection's link, which the session's end lets go of.
        mutating func dropMover() {
            mover = nil
        }
    }

    /// Over QUIC through the relay, tries a path straight to the Mac and moves the whole connection onto it when it opens, and back to the relay when it goes. The session itself never notices.
    /// `startsOnRelay` is false for a session that began on the LAN: its link is given the relay route first, and the mover moves it there once that path validates. `leftSilent` says the path it is leaving had stopped answering.
    func startQuicDirectPath(on connection: ClientConnection, relay: RelaySession, startsOnRelay: Bool = true, leftSilent: Bool = false) {
        guard let link = connection.quic,
              let relayAddress = QuicAddress.resolve(host: relay.videoHost, port: relay.videoPort)
        else { return }
        if !startsOnRelay { link.useRelay(QuicEndpoint.RelayRoute(address: relayAddress, token: relay.videoToken)) }
        let mover = QuicDirectPath(
            link: link,
            relay: relayAddress,
            role: .dialer,
            videoToken: relay.videoToken,
            startsOnRelay: startsOnRelay,
            leftSilent: leftSilent,
            peerLookup: relayRoutes.peerLookup(),
            restarts: { [weak self] in self?.lock.withLock { self?.path.restarts } ?? 0 },
            onChange: { [weak self] change in self?.apply(change) }
        )
        let (announced, replaced) = lock.withLock { (path.announced, path.mover) }
        if let announced { mover.announced(announced) }
        if let knownPeer = replaced?.lastKnownPeer { mover.remember(peer: knownPeer) }
        if let replaced { mover.inherit(replaced.standing) }
        let task = Task { await mover.run() }
        let (isInstalled, previous) = lock.withLock { () -> (Bool, Task<Void, Never>?) in
            // The session can end while the mover is built: installed then, it kept knocking for a session that was gone.
            guard control === connection else { return (false, nil) }
            path.mover = mover
            defer { tasks.directPath = task }
            return (true, tasks.directPath)
        }
        previous?.cancel()
        guard isInstalled else { return task.cancel() }
        announceHostCandidates()
        NATMappingCache.shared.refreshIfStale()
    }

    /// The phone's network changed: the path that was proven belongs to the old one. A mover starts knocking again at its fast pace; a session that began on the LAN has none yet and is carried onto the relay.
    public func restartDirectPath() {
        let (hasMover, isReady) = lock.withLock { () -> (Bool, Bool) in
            path.restarts += 1
            return (path.mover != nil, lifecycle.isReady)
        }
        NATMappingCache.shared.invalidate()
        if !hasMover, isReady { carryOverToRelay(trigger: .networkRestart) }
    }

    /// Says what the direct-path attempt has come to, once per change.
    func reportDirectPath(_ outcome: DirectPath) {
        let changed = lock.withLock { () -> Bool in
            guard let next = path.reportedDirectPath.updated(with: outcome) else { return false }
            path.reportedDirectPath = next
            return true
        }
        guard changed else { return }
        emit(.directPath(outcome))
    }

    /// Tells the Mac this phone's global IPv6 addresses so it can knock toward them: ICE's host candidates. Sent once ready and again with every new mover, which follows a network change, so the Mac's list replaces the stale one. Only to a Mac that said it reads them.
    /// `onlyIfChanged` is for the periodic recheck: a new mover always sends, since the Mac drops its list with the old path.
    func announceHostCandidates(onlyIfChanged: Bool = false) {
        guard isReady,
              lock.withLock({ mac.hello?.acceptsClientCandidates == true && path.mover != nil }),
              let link = connection()?.quic, let port = link.localPort
        else { return }
        let addresses = HostCandidates.current(port: port, includeLocal: false)
        let unchanged = lock.withLock { () -> Bool in
            defer { path.sentCandidates = addresses }
            return path.sentCandidates == addresses
        }
        guard !(onlyIfChanged && unchanged), let payload = try? MessageCodec.encode(DirectCandidates(addresses: addresses)) else { return }
        link.send(Frame(kind: .directCandidates, payload: payload))
    }

    private func apply(_ change: QuicDirectPath.Change) {
        switch change {
        case .report(let outcome):
            reportDirectPath(outcome)
        case .verdictDue:
            reportDirectPath(lock.withLock { path.reportedDirectPath }.verdict())
        case .probeRefused(let spareIDs):
            emit(.directProbeRefused(spareIDs: spareIDs))
        case .recheckCandidates:
            announceHostCandidates(onlyIfChanged: true)
        case .renewRelay:
            clientSessionLog.notice("path: asking the relay for a new route")
            carryOverToRelay(trigger: nil)
        case .onPath(let kind):
            moved(onto: kind)
        }
    }

    private func moved(onto kind: PathKind) {
        let previous = lock.withLock { () -> PathKind? in
            // A mover's report can outlive the session it moved.
            guard lifecycle.isLive, path.reported != kind else { return nil }
            let previous = path.reported
            path.reported = kind
            notePathMoveLocked(from: previous, to: kind)
            return previous
        }
        guard let previous else { return }
        clientSessionLog.notice("path: \(String(describing: previous), privacy: .public) -> \(String(describing: kind), privacy: .public)")
        emit(.path(kind))
        // The unanswered-move check counts from here, so the Mac is asked now rather than at the next second's ping.
        if previous == .relay || kind == .relay { sendPing() }
        switch kind {
        case .relay: emit(.note("The connection moved back to the relay."))
        case .ipv6, .forward, .punched: emit(.note("The connection moved straight to the Mac."))
        case .lan: emit(.note("The connection moved to the Mac on this network."))
        case .tailnet: emit(.note("The connection moved to the Mac through Tailscale."))
        }
    }

    /// Where the Mac says it can be reached on its own network. It may arrive before the handshake is done, and is then held until the session is ready: the app remembers these under the Mac's ID, and until the pin is checked nothing says this is that Mac.
    func handleDirectCandidates(_ frame: Frame) {
        guard let candidates = try? MessageCodec.decode(DirectCandidates.self, from: frame.payload) else { return }
        // The look and the write share one critical section: written after a look taken earlier, the addresses landed on a session a disconnect had torn down in between.
        let (isReady, mover) = lock.withLock { () -> (Bool, QuicDirectPath?) in
            switch lifecycle.state {
            case .ready:
                path.announced = candidates
                return (true, path.mover)
            case .idle, .dialling, .ended: return (false, nil)
            case .awaitingServerHello, .awaitingServerCommit, .awaitingServerReveal, .awaitingUserConfirmation, .awaitingPairResult:
                path.heldUntilReady = candidates
                return (false, nil)
            }
        }
        if isReady { announce(candidates, to: mover) }
    }

    /// Tells the mover and the app, for candidates already recorded as announced under `lock`.
    func announce(_ candidates: DirectCandidates, to mover: QuicDirectPath?) {
        mover?.announced(candidates)
        emit(.hostAddresses(candidates.addresses))
    }

    public var isOnQuic: Bool { connection()?.isQuic == true }
}
