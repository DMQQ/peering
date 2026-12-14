import Foundation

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

    public let rows: [Row]

    public init(stage: LinkRecoveryIndicator.Stage) {
        let lead: [Step]
        let current: Step
        switch stage {
        case .movingToRelay:
            lead = [.linkLost]
            current = .moveToRelay
        case .waitingForMac:
            lead = [.linkLost]
            current = .waitForMac
        case .redialling(_, let overRelay):
            lead = [.linkLost]
            current = .reachMac(overRelay: overRelay)
        }
        var rows = lead.map { Row(step: $0, state: .done) }
        rows.append(Row(step: current, state: .current))
        var after: [Step] = [.secure, .resumePicture]
        if case .moveToRelay = current { after.insert(.reachMac(overRelay: true), at: 0) }
        if case .waitForMac = current { after.insert(.reachMac(overRelay: nil), at: 0) }
        rows += after.map { Row(step: $0, state: .pending) }
        self.rows = rows
    }
}
