import Foundation

@testable import RemoteCore

/// What a session told the app, in order, with the phase it was in when each event arrived. The app builds its path chip, history record and relay time from these, so the order and the count are the contract.
final class PathSignalTimeline: @unchecked Sendable {
    struct Step: Equatable {
        enum Kind: Equatable {
            case phase(ClientSession.Phase)
            case path(PathKind)
            case stall(Bool)
            case handover(HandoverReport.Outcome)
            case hostAddresses([String])
        }

        let kind: Kind
        /// The session's phase as the event was delivered.
        let phaseThen: ClientSession.Phase
    }

    /// Guards `recorded` and `phaseProbe`.
    private let lock = NSLock()
    private var recorded: [Step] = []
    private var phaseProbe: (@Sendable () -> ClientSession.Phase)?

    func watch(_ session: ClientSession) {
        lock.withLock { phaseProbe = { [weak session] in session?.phase ?? .idle } }
    }

    func record(_ event: ClientSession.Event) {
        let kind: Step.Kind
        switch event {
        case .phase(let phase): kind = .phase(phase)
        case .path(let path): kind = .path(path)
        case .linkStalled(let stalled): kind = .stall(stalled)
        case .handover(let report): kind = .handover(report.outcome)
        case .hostAddresses(let addresses): kind = .hostAddresses(addresses)
        default: return
        }
        // Read outside the lock: the session's own lock is taken inside `phase`.
        let probe = lock.withLock { phaseProbe }
        let step = Step(kind: kind, phaseThen: probe?() ?? .idle)
        lock.withLock { recorded.append(step) }
    }

    var steps: [Step] { lock.withLock { recorded } }

    var paths: [PathKind] {
        steps.compactMap { if case .path(let path) = $0.kind { return path } else { return nil } }
    }

    /// Every phase the session reported, so a test can say it never left ready.
    var phases: [ClientSession.Phase] {
        steps.compactMap { if case .phase(let phase) = $0.kind { return phase } else { return nil } }
    }

    var stalls: [Bool] {
        steps.compactMap { if case .stall(let stalled) = $0.kind { return stalled } else { return nil } }
    }

    var handovers: [HandoverReport.Outcome] {
        steps.compactMap { if case .handover(let outcome) = $0.kind { return outcome } else { return nil } }
    }

    /// The phase the session was in as each path change arrived.
    var phasesAtPathChanges: [ClientSession.Phase] {
        steps.compactMap { if case .path = $0.kind { return $0.phaseThen } else { return nil } }
    }

    func wait(within seconds: TimeInterval = 10, until condition: (PathSignalTimeline) -> Bool) async -> Bool {
        await waitUntil(within: seconds) { condition(self) }
    }
}
