import Foundation
import RemoteCore

/// The steps a reconnect actually goes through, with the one under way marked, for the card that shows them.
public struct ReconnectChecklist: Equatable, Sendable {
    public enum Step: Equatable, Sendable {
        case linkLost
        case moveToRelay
        case waitForMac
        case reachMac(overRelay: Bool?)
        case secure
        case resumePicture
    }

    public enum State: Equatable, Sendable {
        case done, current, pending
    }

    public struct Row: Equatable, Sendable {
        public let step: Step
        public let state: State
    }

    /// How far the connection has got, beyond what the stage says: a redial passes through a handshake and a first picture, and a recovered link has done everything.
    public enum Reached: Equatable, Sendable {
        case nothingYet, handshake, ready, recovered

        /// How far a redial has got, read off its phase.
        public init(redialPhase: ClientSession.Phase) {
            switch redialPhase {
            case .handshaking: self = .handshake
            case .ready: self = .ready
            default: self = .nothingYet
            }
        }
    }

    /// What began the reconnect, which decides whether the list may say a link was lost.
    public enum Origin: Equatable, Sendable {
        /// The link went while the session was in use.
        case dropped
        /// The app is putting back a session that ended while it was away or closed, so nothing was lost in front of the person.
        case reopened
    }

    public let rows: [Row]

    public init(stage: LinkRecoveryIndicator.Stage, reached: Reached = .nothingYet, origin: Origin = .dropped) {
        let current: Step
        switch stage {
        case .movingToRelay: current = .moveToRelay
        case .waitingForMac: current = .waitForMac
        case .redialling(_, let overRelay): current = .reachMac(overRelay: overRelay)
        }
        var rows = origin == .dropped ? [Row(step: .linkLost, state: .done)] : []
        rows.append(Row(step: current, state: .current))
        var after: [Step] = [.secure, .resumePicture]
        if case .moveToRelay = current { after.insert(.reachMac(overRelay: true), at: 0) }
        if case .waitForMac = current { after.insert(.reachMac(overRelay: nil), at: 0) }
        rows += after.map { Row(step: $0, state: .pending) }
        self.rows = Self.advanced(rows, to: reached)
    }

    private static func advanced(_ rows: [Row], to reached: Reached) -> [Row] {
        let current: Int?
        switch reached {
        case .nothingYet: return rows
        case .recovered: current = nil
        case .handshake: current = rows.firstIndex { $0.step == .secure }
        case .ready: current = rows.firstIndex { $0.step == .resumePicture }
        }
        return rows.enumerated().map { index, row in
            guard let current else { return Row(step: row.step, state: .done) }
            // Only a step that comes later can be the one under way; a stall has nothing before the Mac answers.
            guard index >= (rows.firstIndex { $0.state == .current } ?? 0) else { return row }
            return Row(step: row.step, state: index < current ? .done : index == current ? .current : .pending)
        }
    }
}
