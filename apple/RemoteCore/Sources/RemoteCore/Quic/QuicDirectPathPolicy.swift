import Foundation

/// Decides what a relayed QUIC session does about a path straight to its peer: when to ask the relay where the peer is, what to knock on or probe, when to move onto a validated path, and when to fall back to the relay. Pure, so the timing is tested without sockets.
///
/// The phone (``Role/dialer``) probes and moves; QUIC lets only the client migrate. The Mac (``Role/listener``) knocks so its NAT lets the phone's probes in, and follows wherever the phone's packets come from.
public struct QuicDirectPathPolicy: Sendable {
    public enum Role: Sendable { case dialer, listener }

    public enum Action: Sendable, Equatable {
        case askRelay
        /// A small question to an address; only one that answers is worth asking quiche to validate.
        case echo(QuicAddress)
        case probe(QuicAddress)
        case knock(QuicAddress)
        case migrate(to: QuicAddress)
        case refreshRelayBinding
        case report(ClientSession.DirectPath)
        /// The attempt has run its time without opening.
        case verdictDue
        case onPath(PathKind)
        /// The phone's network changed: the owner asks the relay for a new route and starts a new mover on it.
        case renewRelay
        /// Time to see whether this end's own addresses changed and, if so, tell the peer again.
        case recheckCandidates
    }

    /// A direct path this long without a single packet is gone (a NAT mapping expired, a network went): back to the relay, whose route is kept warm for this.
    static let silenceBeforeFallback: Duration = .milliseconds(1500)
    /// The relay forgets a route it has not heard from; the bind is repeated while the session runs direct.
    static let relayRefreshInterval: Duration = .seconds(10)
    /// How often the silence on a direct path is checked.
    static let directCheckInterval: Duration = .milliseconds(250)
    /// Still no packet this long after falling back to the relay means the relay's route to this phone is stale too (the phone's address changed under it), so a new one is asked for rather than waiting for the session's own watchdog.
    static let relayStillSilentAfterFallback: Duration = .milliseconds(1500)
    /// A new relay route costs an allocation, so one is not asked for again within this.
    static let renewCooldown: Duration = .seconds(5)
    /// An address that failed validation is left alone this long. Trap: probing it again every few seconds, as the slow schedule does, wedged the sender of the connection for ~15 s a time after the fourth or so repeat (reproduced on loopback with a dead address; one re-probe, or none, never did), killing a session whose live path was fine. On LTE the Mac's LAN address fails every time.
    static let probeCooldownAfterFailure: Duration = .seconds(60)
    /// quiche refused a probe (no spare id yet, usually): asked again after this, not every tick.
    static let probeRetryAfterRefusal: Duration = .seconds(1)
    /// Temporary IPv6 addresses rotate about daily without any network change, and the new one is where packets leave from.
    static let candidateRecheckInterval: Duration = .seconds(60)

    public let role: Role
    public let relay: QuicAddress
    /// Whether this device has a Tailscale address of its own, which decides what a `100.64.0.0/10` peer is.
    public let onTailnet: Bool
    private var schedule: DirectPathSchedule
    /// Where the relay saw the peer.
    private var candidate: QuicAddress?
    /// What the peer said it can be reached at: on the phone, the Mac's addresses on its own network (the path when both ends share one, since most routers will not loop the relay's address back) and its global IPv6 ones; on the Mac, the phone's global IPv6 ones, to knock on.
    private(set) var announced: [Candidate] = []
    public private(set) var direct: QuicAddress?
    private var lastRefresh: ContinuousClock.Instant
    private var lastCandidateCheck: ContinuousClock.Instant
    private var verdictGiven = false
    /// A session carried over from the LAN: the relay path is probed and moved to before anything else.
    private var relayPending: Bool
    /// When the last fall back to the relay happened, until the relay path has been judged or a new route asked for.
    private var fellBackAt: ContinuousClock.Instant?
    private var lastRenewAt: ContinuousClock.Instant?
    private var failedAt: [QuicAddress: ContinuousClock.Instant] = [:]
    private var echoed: Set<QuicAddress> = []
    /// Addresses quiche is validating now, so one answer does not start a second probe.
    private var probing: Set<QuicAddress> = []
    private var refusedAt: [QuicAddress: ContinuousClock.Instant] = [:]
    /// Whether this attempt has had its fast rounds restarted for a newly named address; once only, since a NAT that names a new port on every ask would otherwise keep them going all session.
    private var hurried = false
    private let startedAt: ContinuousClock.Instant
    /// `startsOnRelay` is false for a session that began on the LAN and is being carried onto `relay`.
    public init(role: Role, relay: QuicAddress, startsOnRelay: Bool = true, onTailnet: Bool = false, now: ContinuousClock.Instant = .now) {
        self.role = role
        self.relay = relay
        self.onTailnet = onTailnet
        relayPending = role == .dialer && !startsOnRelay
        schedule = DirectPathSchedule(now: now)
        lastRefresh = now
        lastCandidateCheck = now
        startedAt = now
    }

    /// How long a move back to the relay may take before the session judges the silence again.
    static let moveAllowance: Duration = .seconds(CarryOverPolicy.moveWindow)

    /// The phone is moving the connection back to the relay (fallen back, a new route asked for, or a carried session waiting for the relay path), so the silence it causes is the move, not a dead Mac.
    public func isMovingToRelay(now: ContinuousClock.Instant) -> Bool {
        guard role == .dialer else { return false }
        if relayPending { return now - startedAt < Self.moveAllowance }
        if let fellBackAt, now - fellBackAt < Self.moveAllowance { return true }
        if direct == nil, let lastRenewAt, now - lastRenewAt < Self.moveAllowance { return true }
        return false
    }

    /// Time until the next ``tick(now:silence:)``.
    public var interval: Duration { worthProbing.isEmpty ? Self.directCheckInterval : schedule.intervalToNextProbe }

    /// Addresses that would beat the path in use: any, while on the relay; only a better ranked one, while direct.
    private var worthProbing: [QuicAddress] {
        let all = announced.map(\.address) + (candidate.map { [$0] } ?? [])
        guard let direct else { return all }
        return announced.map(\.address).filter { $0 != direct && beats($0, direct) }
    }

    /// The part of a tick that watches the path in use, to be run every ``directCheckInterval``: probing slows to one round in five seconds once the first attempts are spent, and a dead path noticed that late outlasts the session's own 10 s watchdog.
    public mutating func checkPath(now: ContinuousClock.Instant, silence: Duration?) -> [Action] {
        if relayPending { return [] }
        var actions: [Action] = []
        if direct != nil, role == .dialer, let silence, silence > Self.silenceBeforeFallback {
            actions += fallBack(now: now)
        }
        if role == .dialer, direct == nil, let fellBackAt, let silence,
           silence > Self.relayStillSilentAfterFallback, now - fellBackAt >= Self.relayStillSilentAfterFallback {
            self.fellBackAt = nil
            actions += renewIfDue(now: now)
        }
        // Not while on the LAN: a route kept alive there is relay time metered for nothing, and leaving the LAN asks for a new one.
        if now - lastRefresh >= Self.relayRefreshInterval, directKind != .lan {
            lastRefresh = now
            actions.append(.refreshRelayBinding)
        }
        if now - lastCandidateCheck >= Self.candidateRecheckInterval {
            lastCandidateCheck = now
            actions.append(.recheckCandidates)
        }
        return actions
    }

    public mutating func tick(now: ContinuousClock.Instant, silence: Duration?) -> [Action] {
        if relayPending { return failedRecently(relay, now: now) ? [] : [.probe(relay)] }
        var actions = checkPath(now: now, silence: silence)
        let targets = worthProbing.filter { !failedRecently($0, now: now) }
        guard !targets.isEmpty || direct == nil else { return actions }
        if direct == nil, schedule.asksRelayForPeerAddress(knowsPeer: candidate != nil) { actions.append(.askRelay) }
        // The Mac's NAT is opened toward the phone's public address only: a local one needs no knock.
        if let candidate, direct == nil { actions.append(.knock(candidate)) }
        // The Mac's IPv6 firewall, like a NAT, admits the phone only after the Mac has sent toward it.
        if role == .listener { actions += targets.filter { kind(of: $0) == .ipv6 }.map(Action.knock) }
        if role == .dialer { actions += probeActions(for: targets, now: now) }
        schedule.probeSent()
        if direct == nil, !verdictGiven, schedule.verdictIsDue(now: now) {
            verdictGiven = true
            actions.append(.verdictDue)
        }
        return actions
    }

    private mutating func probeActions(for targets: [QuicAddress], now: ContinuousClock.Instant) -> [Action] {
        var actions: [Action] = []
        // Only an address that answered the echo is probed: one that stays silent would stall the live path (see ``DirectProbe``).
        for address in targets where !probing.contains(address) && !refusedRecently(address, now: now) {
            if echoed.contains(address) {
                probing.insert(address)
                actions.append(.probe(address))
            } else {
                actions.append(.echo(address))
            }
        }
        return actions
    }

    /// An answer from `address`: the first one for it starts the real validation.
    public mutating func echoAnswered(_ address: QuicAddress, now: ContinuousClock.Instant) -> [Action] {
        guard role == .dialer, !relayPending else { return [] }
        echoed.insert(address)
        guard worthProbing.contains(address), !failedRecently(address, now: now), !refusedRecently(address, now: now), !probing.contains(address) else { return [] }
        probing.insert(address)
        return [.probe(address)]
    }

    /// quiche would not start validating `address`, so no path event will ever settle it: it goes back to waiting for its turn.
    public mutating func probeRefused(_ address: QuicAddress, now: ContinuousClock.Instant) {
        probing.remove(address)
        refusedAt[address] = now
    }

    private func refusedRecently(_ address: QuicAddress, now: ContinuousClock.Instant) -> Bool {
        refusedAt[address].map { now - $0 < Self.probeRetryAfterRefusal } ?? false
    }

    private func failedRecently(_ address: QuicAddress, now: ContinuousClock.Instant) -> Bool {
        failedAt[address].map { now - $0 < Self.probeCooldownAfterFailure } ?? false
    }

    /// The relay's answer to where the peer is: nil when it has not heard from it yet.
    public mutating func peerAddressAnswered(_ address: QuicAddress?) -> [Action] {
        guard direct == nil else { return [] }
        if let address, address != candidate, !hurried {
            hurried = true
            schedule.hurry()
        }
        candidate = address
        return [.report(address.map { .probing(peer: Self.text($0)) } ?? .noAddress)]
    }

    /// The Mac's public address as last heard from the relay, for a mover that replaces this one.
    public var lastKnownPeer: QuicAddress? { candidate }

    /// A public address learnt by an earlier mover, tried before the relay has answered.
    public mutating func remember(peer: QuicAddress) {
        guard direct == nil, candidate == nil else { return }
        candidate = peer
    }

    /// The peer's announcement, which replaces the last one: it is sent again when the peer's network changes.
    public mutating func announcedAddresses(_ addresses: [QuicAddress]) {
        // A handful: each is probed every round, and a list from the peer must not turn this end into a scanner.
        var forwardSeen = false
        let next = Array(addresses.compactMap { Candidate.announced($0, onTailnet: onTailnet) }.filter { candidate in
            guard candidate.kind == .forward else { return true }
            // One only, the router's forward: any more would let a peer aim this end's echoes at strangers.
            defer { forwardSeen = true }
            return !forwardSeen
        }.prefix(Self.announcedLimit))
        // An address that arrives after the fast rounds are spent would otherwise wait for the slow schedule.
        if direct == nil, !Set(next).isSubset(of: Set(announced)) { schedule.hurry() }
        announced = next
    }

    public mutating func handle(_ event: QuicConnection.PathEvent, now: ContinuousClock.Instant = .now) -> [Action] {
        switch (role, event) {
        case (.dialer, .validated(_, let peer)) where relayPending && peer == relay:
            relayPending = false
            return [.migrate(to: relay), .onPath(.relay)]
        case (.dialer, .validated(_, let peer)) where peer != relay:
            probing.remove(peer)
            guard beats(peer, direct) else { return [] }
            direct = peer
            return [.migrate(to: peer), .report(.open(peer: Self.text(peer))), .onPath(kind(of: peer))]
        case (.listener, .peerMigrated(_, let peer)):
            if peer == relay { return fallBack(now: now) }
            guard direct != peer else { return [] }
            direct = peer
            return [.report(.open(peer: Self.text(peer))), .onPath(kind(of: peer))]
        case (.dialer, .failedValidation(_, let peer)) where peer == relay && relayPending:
            // The route this session was carried onto is not one the relay knows this phone by. Probing it every tick for ever would keep the LAN connection, still the one carrying the picture, from sending.
            failedAt[relay] = now
            return renewIfDue(now: now)
        case (.dialer, .failedValidation(_, let peer)) where peer == relay && direct == nil && !relayPending:
            // The move back to the relay did not validate: its route to this phone is not the one the phone is on.
            return renewIfDue(now: now)
        case (_, .failedValidation(_, let peer)), (_, .closed(_, let peer)):
            if peer != direct, peer != relay {
                failedAt[peer] = now
                probing.remove(peer)
                echoed.remove(peer)
            }
            return peer == direct ? fallBack(now: now) : []
        default:
            return []
        }
    }

    /// The phone's network changed: whatever path was proven belongs to the old one.
    public mutating func networkChanged(now: ContinuousClock.Instant) -> [Action] {
        schedule.restart(now: now)
        failedAt = [:]
        echoed = []
        probing = []
        refusedAt = [:]
        hurried = false
        fellBackAt = nil
        // The Mac's public address is kept: a NAT that filters by port alone lets a knock from the new network through, and trying it costs nothing.
        verdictGiven = false
        // A new route, not the old one: the relay pins a route to the address it was bound from for 25 s after it last heard it, so moving the old one to the new network stalls.
        if role == .dialer {
            direct = nil
            lastRenewAt = now
            return [.renewRelay, .report(.notTried)]
        }
        return fallBack(now: now) + [.report(.notTried)]
    }

    /// The relay is told this phone's current address first, so the move back lands on a route that is not pinned to an old one.
    private mutating func fallBack(now: ContinuousClock.Instant) -> [Action] {
        guard let left = direct else { return [] }
        direct = nil
        echoed.remove(left)
        probing.remove(left)
        guard role == .dialer else { return [.onPath(.relay)] }
        fellBackAt = now
        lastRefresh = now
        return [.refreshRelayBinding, .migrate(to: relay), .onPath(.relay)]
    }

    private mutating func renewIfDue(now: ContinuousClock.Instant) -> [Action] {
        if let lastRenewAt, now - lastRenewAt < Self.renewCooldown { return [] }
        lastRenewAt = now
        return [.renewRelay]
    }
}
