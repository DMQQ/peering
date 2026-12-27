import Foundation
import PeeringKit
import RemoteCore

/// A wire in a race is held back until it wins, so a loser's failure never reads as the Mac dropping.
typealias WireGate = HeldUntilAdmitted<ClientSession.VideoEvent>

nonisolated extension HeldUntilAdmitted where Event == ClientSession.VideoEvent {
    func pass(video event: ClientSession.VideoEvent) -> Bool { pass(event) }

    func admit(into renderer: VideoRenderer) {
        admit { event in
            switch event {
            case .frame(let frame): renderer.enqueue(frame)
            case .config(let config): renderer.configure(config)
            default: break
            }
        }
    }
}

/// LAN is tried first (free and faster); the relay starts after a short head start, sooner if the LAN fails. A relay winner moves onto the LAN later via the usual Bonjour switch.
@MainActor
final class DialRace {
    private struct Entry {
        let wire: ClientSession
        let gate: WireGate
        let path: ConnectionPath
        var buffer: [ClientSession.Event] = []
    }

    private weak var session: MacSession?
    /// The dial both legs are attempts at, which their events are handed over with.
    private let dial: Int
    private var entries: [Entry] = []
    private var referee = DialRaceReferee()
    private let startedAt = ContinuousClock.now
    private var startLater: Task<Void, Never>?
    private var lanGrace: Task<Void, Never>?
    private var queued: (() -> Void)?
    private(set) var isDecided = false
    private weak var winner: ClientSession?

    init(session: MacSession) {
        self.session = session
        dial = session.lifecycle.dialNumber
    }

    func add(_ wire: ClientSession, gate: WireGate, path: ConnectionPath) {
        entries.append(Entry(wire: wire, gate: gate, path: path))
        referee.addLeg(path)
    }

    func startLater(after delay: Duration, _ dial: @escaping () -> Void) {
        queued = dial
        startLater = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.startQueued()
        }
    }

    private func startQueued() {
        guard !isDecided, let dial = queued else { return }
        queued = nil
        startLater?.cancel()
        dial()
    }

    private var now: TimeInterval {
        let span = startedAt.duration(to: .now)
        return Double(span.components.seconds) + Double(span.components.attoseconds) / 1e18
    }

    func receive(_ event: ClientSession.Event, from wire: ClientSession) {
        guard let index = entries.firstIndex(where: { $0.wire === wire }) else { return }
        // Sent before the winner was admitted and delivered after: still the session's.
        guard !isDecided else {
            if wire === winner { session?.apply(event, ofDial: dial) }
            return
        }
        guard let session, isStillWanted(by: session) else {
            cancel()
            return
        }
        entries[index].buffer.append(event)
        switch event {
        case .relayQuotaExceeded:
            referee.legRefusedOnQuota(index)
        case .phase(.confirming):
            act(on: referee.legIsPairing(index), in: session)
        case .phase(.ready):
            act(on: referee.legReady(index, at: now), in: session)
        case .phase(.failed), .phase(.disconnected):
            session.noteRouteFailed(entries[index].path, reason: wire.failureReason)
            act(on: referee.legFailed(index, at: now, dialQueued: queued != nil), in: session)
        default:
            break
        }
    }

    private func act(on verdict: DialRaceReferee.Verdict, in session: MacSession) {
        switch verdict {
        case .keepWaiting:
            break
        case .startQueuedDial:
            startQueued()
        case .win(let leg):
            win(leg, in: session)
        case .waitOutLANGrace:
            lanGrace = Task { [weak self, weak session] in
                try? await Task.sleep(for: .seconds(DialRacePolicy.lanGrace))
                guard !Task.isCancelled, let self, let session, !self.isDecided else { return }
                self.act(on: self.referee.graceElapsed(at: self.now), in: session)
            }
        }
    }

    private func isStillWanted(by session: MacSession) -> Bool {
        session.dialRace === self && entries.contains { $0.wire === session.wire }
    }

    private func win(_ index: Int, in session: MacSession) {
        isDecided = true
        startLater?.cancel()
        lanGrace?.cancel()
        queued = nil
        let winner = entries[index]
        self.winner = winner.wire
        for (i, entry) in entries.enumerated() where i != index { entry.wire.disconnect() }
        if !referee.losersOutOfAllowance.isEmpty { session.noteRelayAllowanceSpent() }
        session.wire = winner.wire
        session.connectionPath = winner.path
        session.telemetry.raceWinner = winner.path.rawValue
        session.autoQualityPolicy = AutoQualityPolicy(path: session.autoQualityPath, ceiling: session.videoCeiling)
        winner.wire.videoFallbackEnabled = referee.winnerFallsBackToControlVideo
        session.dialRace = nil
        for event in winner.buffer { session.apply(event, ofDial: dial) }
        winner.gate.admit(into: session.renderer)
    }

    func cancel() {
        isDecided = true
        startLater?.cancel()
        lanGrace?.cancel()
        queued = nil
        for entry in entries { entry.wire.disconnect() }
        if session?.dialRace === self { session?.dialRace = nil }
    }
}
