import Foundation

/// Runs ``QuicDirectPathPolicy`` against one relayed ``QuicFrameLink``: asks the relay where the peer is, carries out the policy's actions on the link's socket, and tells the owner what changed.
///
/// `@unchecked Sendable`: `policy` is guarded by `lock`; everything else is immutable.
public final class QuicDirectPath: @unchecked Sendable {
    public enum Change: Sendable, Equatable {
        case report(ClientSession.DirectPath)
        case verdictDue
        case onPath(PathKind)
        case renewRelay
        case recheckCandidates
        /// quiche refused a probe; once per mover, with the peer's ids left.
        case probeRefused(spareIDs: Int)
    }

    let roleName: String
    private let link: QuicFrameLink
    private let videoToken: Data
    private let restarts: @Sendable () -> Int
    private let onChange: @Sendable (Change) -> Void
    let lock = NSLock()
    var policy: QuicDirectPathPolicy
    var lastHeartbeat: ContinuousClock.Instant?
    private var reportedRefusal = false
    private var lastOutcome: ClientSession.DirectPath = .notTried
    /// What the attempt last came to, for the session's end.
    public var outcome: ClientSession.DirectPath { lock.withLock { lastOutcome } }
    var lastSilenceNote: ContinuousClock.Instant?
    /// For the log only: what repeats is counted, and the heartbeat is said when the path's state moves.
    var repeats = LogTally(every: .seconds(60))
    var health = LogChangeGate<PathHealth>(repeatingAfter: .seconds(60))
    /// Why each answering address is not moved onto, as last logged.
    var loggedBlockers: [QuicAddress: PathStanding.Blocker] = [:]
    private let peerLookup: RelayPeerLookup

    /// `restarts` is a counter the owner bumps when the network changes. `leftSilent` is for a session carried off a path that had stopped answering.
    public init(
        link: QuicFrameLink,
        relay: QuicAddress,
        role: QuicDirectPathPolicy.Role,
        videoToken: Data,
        startsOnRelay: Bool = true,
        leftSilent: Bool = false,
        peerLookup: RelayPeerLookup = RelayPeerLookup(url: ProtocolInfo.relaySignallingURL),
        restarts: @escaping @Sendable () -> Int = { 0 },
        onChange: @escaping @Sendable (Change) -> Void
    ) {
        roleName = role == .dialer ? "phone" : "Mac"
        self.link = link
        self.videoToken = videoToken
        self.restarts = restarts
        self.onChange = onChange
        self.peerLookup = peerLookup
        policy = QuicDirectPathPolicy(role: role, relay: relay, startsOnRelay: startsOnRelay, leftSilent: leftSilent, onTailnet: HostCandidates.thisDeviceOnTailnet())
    }

    public var isDirect: Bool { lock.withLock { policy.direct != nil } }
    public var isMovingToRelay: Bool { lock.withLock { policy.isMovingToRelay(now: .now) } }
    /// The kind of path in use, nil while on the relay.
    public var directKind: PathKind? { lock.withLock { policy.directKind } }
    /// The last path moved to, nil while the session is still on the one it arrived on.
    public var movedTo: PathKind? { lock.withLock { lastMovedTo } }
    private var lastMovedTo: PathKind?
    public var lastKnownPeer: QuicAddress? { lock.withLock { policy.lastKnownPeer } }
    public func remember(peer: QuicAddress) { lock.withLock { policy.remember(peer: peer) } }
    /// What this mover learnt about the peer's addresses, and takes over from the mover it replaces: a new relay route must not wipe a path's rest.
    var standing: PathStanding { lock.withLock { policy.standing } }
    func inherit(_ standing: PathStanding) { lock.withLock { policy.standing = standing } }

    /// The Mac's announcement of where it can be reached besides the relay.
    public func announced(_ candidates: DirectCandidates) {
        let addresses = candidates.addresses.compactMap(DirectCandidates.parse).compactMap { QuicAddress(host: $0.host, port: $0.port) }
        lock.withLock { policy.announcedAddresses(addresses) }
    }

    /// Until the task is cancelled.
    public func run() async {
        let owner = link.installPathEvent { [weak self] event in
            guard let self else { return }
            let actions = lock.withLock { policy.handle(event) }
            log(event: event, produced: actions)
            link.onPath { [weak self] context in _ = self?.perform(actions, context) }
        }
        defer { link.clearPathEvent(installedAs: owner) }
        let lookup = peerLookup
        var seenRestarts = restarts()
        while !Task.isCancelled {
            let asksRelay = await tick()
            if asksRelay { await askRelay(lookup) }
            let interval = lock.withLock { policy.interval }
            var waited = Duration.zero
            while waited < interval, !Task.isCancelled, restarts() == seenRestarts {
                try? await Task.sleep(for: DirectPathSchedule.fastInterval)
                waited += DirectPathSchedule.fastInterval
                watchPath()
            }
            if restarts() != seenRestarts {
                seenRestarts = restarts()
                let actions = lock.withLock { policy.networkChanged(now: .now) }
                directPathLog.notice("the network changed under the session (\(self.restarts(), privacy: .public) change(s) so far)")
                link.onPath { [weak self] context in _ = self?.perform(actions, context) }
            }
        }
        await lookup.close()
    }

    /// Between probe rounds, which can be five seconds apart: the silence on the path in use is still looked at every quarter second.
    private func watchPath() {
        link.onPath { [weak self] context in
            guard let self, let context else { return }
            let actions = readPath(context) + lock.withLock { policy.checkPath(now: .now, silence: context.silence) }
            noteHealth(context)
            _ = perform(actions, context)
        }
    }

    /// Tells the policy what quiche measures on the path in use and which addresses answered since the last look. Returns what the answers lead to.
    private func readPath(_ context: QuicFrameLink.PathContext) -> [QuicDirectPathPolicy.Action] {
        let sample = context.connection.pathSample
        let answers = context.takeProbeReplies().map { (address: $0, roundTrip: context.probeRoundTrip(of: $0)) }
        return lock.withLock {
            policy.pathInUse(peer: sample?.peer, roundTrip: sample?.roundTrip)
            return answers.flatMap { policy.echoAnswered($0.address, roundTrip: $0.roundTrip, now: .now) }
        }
    }

    private func tick() async -> Bool {
        await withCheckedContinuation { continuation in
            link.onPath { [weak self] context in
                guard let self, let context else { return continuation.resume(returning: false) }
                let actions = readPath(context) + lock.withLock { policy.tick(now: .now, silence: context.silence) }
                noteHeldBack()
                continuation.resume(returning: perform(actions, context))
            }
        }
    }

    private func askRelay(_ lookup: RelayPeerLookup) async {
        guard let answer = try? await lookup.address(videoToken: videoToken) else {
            directPathLog.info("the relay could not say where the peer is")
            apply(lock.withLock { policy.peerAddressAnswered(nil) })
            return
        }
        guard let address = QuicAddress(host: answer.host, port: answer.port) else {
            onChange(.report(.addressUnusable(peer: "\(answer.host):\(answer.port)")))
            return
        }
        apply(lock.withLock { policy.peerAddressAnswered(address) })
    }

    /// For actions that need no socket.
    private func apply(_ actions: [QuicDirectPathPolicy.Action]) {
        link.onPath { [weak self] context in _ = self?.perform(actions, context) }
    }

    /// Returns whether the relay should be asked where the peer is.
    private func perform(_ actions: [QuicDirectPathPolicy.Action], _ context: QuicFrameLink.PathContext?) -> Bool {
        var asksRelay = false
        log(actions: actions, silence: context?.silence)
        for action in actions {
            switch action {
            case .askRelay: asksRelay = true
            case .probe(let peer):
                // quiche raises Validated only when a path becomes validated, so probing one it already validated would never answer.
                if let context, context.connection.isPathValidated(local: context.local, peer: peer) {
                    directPathLog.notice("(\(self.roleName, privacy: .public)) \(peer.description, privacy: .public) is already validated, no probe needed")
                    let followUp = lock.withLock { policy.handle(.validated(local: context.local, peer: peer)) }
                    asksRelay = perform(followUp, context) || asksRelay
                } else if let context, !context.connection.probePath(local: context.local, peer: peer) {
                    let firstRefusal = lock.withLock { () -> Bool in
                        policy.probeRefused(peer, now: .now)
                        defer { reportedRefusal = true }
                        return !reportedRefusal
                    }
                    if firstRefusal { onChange(.probeRefused(spareIDs: context.connection.spareDestinationIDs)) }
                    directPathLog.info("(\(self.roleName, privacy: .public)) quiche refused to probe \(peer.description, privacy: .public), \(context.connection.spareDestinationIDs, privacy: .public) spare id(s)")
                }
            case .echo(let peer): context?.echo(peer)
            case .knock(let peer): context?.knock(peer)
            case .migrate(let peer):
                guard let context, !context.connection.migrate(local: context.local, peer: peer) else { break }
                // The move did not happen, so the session is still on the path being left: for a move back to the relay, a new route is the way out.
                directPathLog.error("(\(self.roleName, privacy: .public)) quiche refused to move to \(peer.description, privacy: .public)")
                if peer == context.relay { onChange(.renewRelay) }
            case .refreshRelayBinding: context?.refreshRelayBinding()
            case .report(let outcome):
                lock.withLock { lastOutcome = outcome }
                onChange(.report(outcome))
            case .verdictDue: onChange(.verdictDue)
            case .onPath(let path):
                lock.withLock { lastMovedTo = path }
                onChange(.onPath(path))
            case .renewRelay: onChange(.renewRelay)
            case .recheckCandidates: onChange(.recheckCandidates)
            }
        }
        return asksRelay
    }
}
