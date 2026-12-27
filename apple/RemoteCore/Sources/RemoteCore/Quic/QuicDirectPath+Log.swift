import Foundation
import os

let directPathLog = Logger(subsystem: "pl.dmq.peering", category: "direct-path")

extension QuicDirectPath {
    /// Every decision the mover takes goes here, so an export says which path a session was on and why it moved.
    func log(event: QuicConnection.PathEvent, produced actions: [QuicDirectPathPolicy.Action]) {
        let roleName = roleName
        directPathLog.notice("(\(roleName, privacy: .public)) path event: \(Self.text(event), privacy: .public)\(Self.suffix(actions), privacy: .public)")
    }

    /// Probes, knocks and relay questions repeat every second or so while an attempt runs (they were half of an export's lines), so they are counted and said once a minute, and before any decision they led to.
    func log(actions: [QuicDirectPathPolicy.Action], silence: Duration?) {
        let roleName = roleName
        for action in actions {
            switch action {
            case .echo:
                // Several a second at first: the answer that starts a probe is what shows in the log.
                break
            case .askRelay, .probe, .knock, .recheckCandidates, .refreshRelayBinding:
                let counted = lock.withLock { repeats.note(Self.text(action)) }
                if let counted { directPathLog.info("(\(roleName, privacy: .public)) \(counted, privacy: .public)") }
            case .migrate, .onPath, .renewRelay, .report, .verdictDue:
                let uncounted = lock.withLock { repeats.takeRest() }
                if let uncounted { directPathLog.info("(\(roleName, privacy: .public)) \(uncounted, privacy: .public)") }
                let quiet = silence.map { " · silent \(Self.milliseconds($0)) ms" } ?? ""
                directPathLog.notice("(\(roleName, privacy: .public)) \(Self.text(action), privacy: .public)\(quiet, privacy: .public)")
            }
        }
    }

    /// How the path in use is doing: a line when its state moves and one a minute while it does not, and one each second while it is silent, the case where a session dies with nothing in the log between the last good second and the failure.
    func noteHealth(_ context: QuicFrameLink.PathContext) {
        let now = ContinuousClock.now
        let (route, checkDue, silenceDue) = lock.withLock { () -> (String, Bool, Bool) in
            let checkDue = lastHeartbeat.map { now - $0 >= Self.heartbeatEvery } ?? true
            if checkDue { lastHeartbeat = now }
            let silent = (context.silence ?? .zero) > Self.silenceWorthNoting
            let silenceDue = silent && (lastSilenceNote.map { now - $0 >= .seconds(1) } ?? true)
            if silenceDue { lastSilenceNote = now }
            return (policy.pathInUseName, checkDue, silenceDue)
        }
        guard checkDue || silenceDue else { return }
        let sample = context.connection.pathSample
        let backlog = context.connection.datagramBacklogBytes
        let state = PathHealth(route: route, sample: sample, backlogBytes: backlog, hearsRelay: context.relaySilence != nil, hearsElsewhere: context.elsewhereSilence != nil)
        let heartbeatDue = checkDue && lock.withLock { health.passes(state, at: now) }
        guard heartbeatDue || silenceDue else { return }
        let roleName = roleName
        let silent = context.silence.map { "\(Self.milliseconds($0))" } ?? "none"
        let fromRelay = context.relaySilence.map { "\(Self.milliseconds($0))" } ?? "none"
        let fromPeer = context.elsewhereSilence.map { "\(Self.milliseconds($0))" } ?? "none"
        let rtt = sample.map { "\(Self.milliseconds($0.roundTrip))" } ?? "none"
        let floor = sample.map { "\(Self.milliseconds($0.minimumRoundTrip))" } ?? "none"
        let window = sample.map { "\($0.congestionWindowBytes / 1024)" } ?? "none"
        let lost = sample.map { "\($0.lostBytes / 1024)" } ?? "none"
        let sent = sample.map { "\($0.sentBytes / 1024)" } ?? "none"
        let kind = silenceDue ? "silent" : "heartbeat"
        let transfer = context.connection.transferSummary
        directPathLog.notice("(\(roleName, privacy: .public)) \(kind, privacy: .public) on \(route, privacy: .public): heard \(silent, privacy: .public) ms ago (relay \(fromRelay, privacy: .public), elsewhere \(fromPeer, privacy: .public)) · rtt \(rtt, privacy: .public) ms (min \(floor, privacy: .public)) · window \(window, privacy: .public) KB · lost \(lost, privacy: .public) of \(sent, privacy: .public) KB · backlog \(backlog, privacy: .public) B · \(transfer, privacy: .public)")
    }

    /// One line each time the reason an answering address is not moved onto changes, so an export says why the session stayed where it was.
    func noteHeldBack() {
        let changed = lock.withLock { () -> [(QuicAddress, PathStanding.Blocker)] in
            let now = policy.heldBack(now: .now)
            defer { loggedBlockers = now }
            return now.filter { loggedBlockers[$0.key] != $0.value }.map { ($0.key, $0.value) }
        }
        let roleName = roleName
        for (address, blocker) in changed {
            directPathLog.notice("(\(roleName, privacy: .public)) not moving to \(QuicDirectPathPolicy.text(address), privacy: .public): \(Self.text(blocker), privacy: .public)")
        }
    }

    private static func text(_ blocker: PathStanding.Blocker) -> String {
        switch blocker {
        case .resting: "it went silent under this session and is resting"
        case .unproven: "it has not kept answering since the session last lost a path"
        case .settling: "the connection moved a moment ago"
        case .unanswered: "it has not answered"
        case .slower: "its answers take clearly longer than the path in use"
        }
    }

    static let heartbeatEvery: Duration = .seconds(5)
    static let silenceWorthNoting: Duration = .seconds(1)

    private static func milliseconds(_ duration: Duration) -> Int {
        let parts = duration.components
        return Int(parts.seconds * 1000 + parts.attoseconds / 1_000_000_000_000_000)
    }

    private static func suffix(_ actions: [QuicDirectPathPolicy.Action]) -> String {
        actions.isEmpty ? " · no change" : " · " + actions.map(text).joined(separator: ", ")
    }

    static func text(_ event: QuicConnection.PathEvent) -> String {
        switch event {
        case .validated(_, let peer): "validated \(QuicDirectPathPolicy.text(peer))"
        case .failedValidation(_, let peer): "failed to validate \(QuicDirectPathPolicy.text(peer))"
        case .peerMigrated(_, let peer): "the peer moved to \(QuicDirectPathPolicy.text(peer))"
        case .closed(_, let peer): "closed \(QuicDirectPathPolicy.text(peer))"
        }
    }

    static func text(_ action: QuicDirectPathPolicy.Action) -> String {
        switch action {
        case .askRelay: "asking the relay where the peer is"
        case .echo(let peer): "asking \(QuicDirectPathPolicy.text(peer)) whether it is there"
        case .probe(let peer): "probing \(QuicDirectPathPolicy.text(peer))"
        case .knock(let peer): "knocking on \(QuicDirectPathPolicy.text(peer))"
        case .migrate(let peer): "moving the connection to \(QuicDirectPathPolicy.text(peer))"
        case .refreshRelayBinding: "refreshing the relay route"
        case .report(let outcome): "direct path: \(outcome.summary)"
        case .verdictDue: "the direct attempt has run out of time"
        case .onPath(let path): "now on the \(path)"
        case .renewRelay: "asking for a new relay route"
        case .recheckCandidates: "checking this end's own addresses"
        }
    }
}
