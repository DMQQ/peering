import Foundation
import os

let directPathLog = Logger(subsystem: "pl.dmq.peering", category: "direct-path")

extension QuicDirectPath {
    /// Every decision the mover takes goes here, so an export says which path a session was on and why it moved. Probes and knocks repeat every second or so while an attempt runs, so they are left at `info`.
    func log(event: QuicConnection.PathEvent, produced actions: [QuicDirectPathPolicy.Action]) {
        let roleName = roleName
        directPathLog.notice("(\(roleName, privacy: .public)) path event: \(Self.text(event), privacy: .public)\(Self.suffix(actions), privacy: .public)")
    }

    func log(actions: [QuicDirectPathPolicy.Action], silence: Duration?) {
        let roleName = roleName
        for action in actions {
            switch action {
            case .askRelay, .probe, .knock:
                directPathLog.info("(\(roleName, privacy: .public)) \(Self.text(action), privacy: .public)")
            case .refreshRelayBinding:
                directPathLog.info("(\(roleName, privacy: .public)) refreshing the relay route")
            case .migrate, .onPath, .renewRelay, .report, .verdictDue:
                let quiet = silence.map { " · silent \(Self.milliseconds($0)) ms" } ?? ""
                directPathLog.notice("(\(roleName, privacy: .public)) \(Self.text(action), privacy: .public)\(quiet, privacy: .public)")
            }
        }
    }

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
        case .probe(let peer): "probing \(QuicDirectPathPolicy.text(peer))"
        case .knock(let peer): "knocking on \(QuicDirectPathPolicy.text(peer))"
        case .migrate(let peer): "moving the connection to \(QuicDirectPathPolicy.text(peer))"
        case .refreshRelayBinding: "refreshing the relay route"
        case .report(let outcome): "direct path: \(outcome.summary)"
        case .verdictDue: "the direct attempt has run out of time"
        case .onPath(let path): "now on the \(path)"
        case .renewRelay: "asking for a new relay route"
        }
    }
}
