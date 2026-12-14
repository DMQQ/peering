import Foundation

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
    /// Over QUIC through the relay, tries a path straight to the Mac and moves the whole connection onto it when it opens, and back to the relay when it goes. The session itself never notices.
    /// `startsOnRelay` is false for a session that began on the LAN: its link is given the relay route first, and the mover moves it there once that path validates.
    func startQuicDirectPath(on connection: ClientConnection, relay: RelaySession, startsOnRelay: Bool = true) {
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
            peerLookup: relayRoutes.peerLookup(),
            restarts: { [weak self] in self?.lock.withLock { self?.directPathRestarts } ?? 0 },
            onChange: { [weak self] change in self?.apply(change) }
        )
        let (announced, knownPeer) = lock.withLock { (announcedCandidates, quicDirectPath?.lastKnownPeer) }
        if let announced { mover.announced(announced) }
        if let knownPeer { mover.remember(peer: knownPeer) }
        let task = Task { await mover.run() }
        let previous = lock.withLock { () -> Task<Void, Never>? in
            quicDirectPath = mover
            defer { directPathTask = task }
            return directPathTask
        }
        previous?.cancel()
        announceHostCandidates()
        NATMappingCache.shared.refreshIfStale()
    }

    /// Tells the Mac this phone's global IPv6 addresses so it can knock toward them: ICE's host candidates. Sent once ready and again with every new mover, which follows a network change, so the Mac's list replaces the stale one. Only to a Mac that said it reads them.
    /// `onlyIfChanged` is for the periodic recheck: a new mover always sends, since the Mac drops its list with the old path.
    func announceHostCandidates(onlyIfChanged: Bool = false) {
        guard isReady,
              lock.withLock({ _serverHello?.acceptsClientCandidates == true && quicDirectPath != nil }),
              let link = connection()?.quic, let port = link.localPort
        else { return }
        let addresses = HostCandidates.current(port: port, includeLocal: false)
        let unchanged = lock.withLock { () -> Bool in
            defer { sentCandidates = addresses }
            return sentCandidates == addresses
        }
        guard !(onlyIfChanged && unchanged), let payload = try? MessageCodec.encode(DirectCandidates(addresses: addresses)) else { return }
        link.send(Frame(kind: .directCandidates, payload: payload))
    }

    private func apply(_ change: QuicDirectPath.Change) {
        switch change {
        case .report(let outcome):
            reportDirectPath(outcome)
        case .verdictDue:
            reportDirectPath(lock.withLock { reportedDirectPath }.verdict())
        case .probeRefused(let spareIDs):
            emit(.directProbeRefused(spareIDs: spareIDs))
        case .recheckCandidates:
            announceHostCandidates(onlyIfChanged: true)
        case .renewRelay:
            clientSessionLog.notice("path: asking the relay for a new route")
            carryOverToRelay(trigger: nil)
        case .onPath(let path):
            let (changed, previous) = lock.withLock { () -> (Bool, PathKind?) in
                let previous = reportedPath
                guard previous != path else { return (false, previous) }
                reportedPath = path
                // A move back to the relay is a new path to judge: the silence that caused it is not a reason to end the session before the move has had its turn.
                if path == .relay {
                    let now = Self.monotonicNow()
                    silenceRestartedAt = now
                    // Only a move off the LAN: a direct path falling back to a relay route the Mac already uses is not one it has to follow.
                    if previous == .lan, CarryOverPolicy.isMoving(startedAt: moveStartedAt, now: now) { carriedOntoRelayAt = now }
                } else if let carriedOntoRelayAt, (lastControlReplyAt ?? 0) < carriedOntoRelayAt {
                    // Moved again before the Mac answered the carry-over: the ping in flight was lost in the switch, and the Mac answered this path's validation, so it gets its own wait.
                    silenceRestartedAt = Self.monotonicNow()
                }
                if previous == .relay, path != .relay { movedOffRelayAt = Self.monotonicNow() }
                return (true, previous)
            }
            guard changed else { return }
            clientSessionLog.notice("path: \(String(describing: previous), privacy: .public) -> \(String(describing: path), privacy: .public)")
            emit(.path(path))
            // The unanswered-move check counts from here, so the Mac is asked now rather than at the next second's ping.
            if previous == .lan, path == .relay { sendPing() } else if previous == .relay, path != .relay { sendPing() }
            switch path {
            case .relay: emit(.note("The connection moved back to the relay."))
            case .ipv6, .forward, .punched: emit(.note("The connection moved straight to the Mac."))
            case .lan: emit(.note("The connection moved to the Mac on this network."))
            case .tailnet: emit(.note("The connection moved to the Mac through Tailscale."))
            }
        }
    }

    /// Where the Mac says it can be reached on its own network: handled in any state, since it may arrive before the handshake is done.
    func handleDirectCandidates(_ frame: Frame) {
        guard let candidates = try? MessageCodec.decode(DirectCandidates.self, from: frame.payload) else { return }
        let mover = lock.withLock { () -> QuicDirectPath? in
            announcedCandidates = candidates
            return quicDirectPath
        }
        mover?.announced(candidates)
        emit(.hostAddresses(candidates.addresses))
    }

    /// How to reach this Mac through the relay, for a session that began on the LAN. Set by the app at dial time; nil when the relay is not allowed.
    var relayRoutes: RelayRoutes {
        get { lock.withLock { _relayRoutes } }
        set { lock.withLock { _relayRoutes = newValue } }
    }

    public var relayAccess: RelayAccess? {
        get { lock.withLock { _relayAccess } }
        set { lock.withLock { _relayAccess = newValue } }
    }

    public var isOnQuic: Bool { connection()?.isQuic == true }
}
