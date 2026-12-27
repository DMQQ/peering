import Foundation

/// Where a client session is in its one life, and the only way it moves on.
/// A value with no lock of its own: ``ClientSession`` holds one under its lock. The phase the app is told and the stage a failure reports are read off the state, so neither can disagree with it.
struct ClientLifecycle: Equatable, Sendable {
    enum State: Equatable, Sendable {
        case idle
        case dialling(DialStep)
        case awaitingServerHello
        case awaitingServerCommit
        case awaitingServerReveal
        case awaitingUserConfirmation(code: String)
        /// The digits stay with the state: they are still what the app shows while the Mac decides.
        case awaitingPairResult(code: String)
        case ready(streaming: Bool)
        /// `reached` is the stage the session was at when it ended.
        case ended(Ending, reached: ConnectStage)
    }

    enum DialStep: Equatable, Sendable {
        /// A relayed dial asks the relay for a tunnel before it opens a socket.
        case askingRelay
        case opening
    }

    enum Ending: Equatable, Sendable {
        case failed(String)
        case disconnected
    }

    enum Step: Equatable, Sendable {
        case dial(DialStep)
        case relayAnswered
        case connected
        case macIsPaired
        case pairingOpened
        case macCommitted
        case macRevealed(code: String)
        case personAccepted
        case macAccepted
        case pictureArrived
        case fail(String)
        case disconnect
    }

    /// What ``take(_:)`` did. A refused step leaves the state as it was.
    struct Outcome: Equatable, Sendable {
        let wasTaken: Bool
        /// The phase to report once the caller's lock is released: the new one when the step changed it, or the refusal of a second dial.
        let announces: ClientSession.Phase?
    }

    private(set) var state: State = .idle

    /// The one place the state changes: takes `step` if the state allows it.
    mutating func take(_ step: Step) -> Outcome {
        guard let next = Self.state(after: step, from: state) else {
            // A dial is the one refusal its caller is told of: a session dials once.
            if case .dial = step { return Outcome(wasTaken: false, announces: Self.refusedDial) }
            return Outcome(wasTaken: false, announces: nil)
        }
        let before = phase
        state = next
        return Outcome(wasTaken: true, announces: phase == before ? nil : phase)
    }

    static let refusedDial = ClientSession.Phase.failed(ClientSession.Failure.busy.errorDescription ?? "busy")

    /// The transition table: the state `step` leads to from `state`, or nil when it is not allowed there.
    static func state(after step: Step, from state: State) -> State? {
        switch (state, step) {
        case (.idle, .dial(let first)): .dialling(first)
        case (.dialling(.askingRelay), .relayAnswered): .dialling(.opening)
        case (.dialling(.opening), .connected): .awaitingServerHello
        case (.awaitingServerHello, .macIsPaired): .ready(streaming: false)
        case (.awaitingServerHello, .pairingOpened): .awaitingServerCommit
        case (.awaitingServerCommit, .macCommitted): .awaitingServerReveal
        case (.awaitingServerReveal, .macRevealed(let code)): .awaitingUserConfirmation(code: code)
        case (.awaitingUserConfirmation(let code), .personAccepted): .awaitingPairResult(code: code)
        case (.awaitingPairResult, .macAccepted): .ready(streaming: false)
        case (.ready(streaming: false), .pictureArrived): .ready(streaming: true)
        // The one step out of an ending: the app applies the `.disconnected` that follows the failure of a session the person closed.
        case (.ended(.failed, let reached), .disconnect): .ended(.disconnected, reached: reached)
        case (.ended, _): nil
        case (_, .disconnect): .ended(.disconnected, reached: stage(of: state))
        // A session that never dialled holds nothing that could fail.
        case (.idle, .fail): nil
        case (_, .fail(let message)): .ended(.failed(message), reached: stage(of: state))
        default: nil
        }
    }

    var phase: ClientSession.Phase {
        switch state {
        case .idle: .idle
        case .dialling: .connecting
        case .awaitingServerHello, .awaitingServerCommit, .awaitingServerReveal: .handshaking
        case .awaitingUserConfirmation(let code), .awaitingPairResult(let code): .confirming(code: code)
        case .ready: .ready
        case .ended(.failed(let message), _): .failed(message)
        case .ended(.disconnected, _): .disconnected
        }
    }

    /// How far the session has got, for ``FailureDiagnosis``.
    var stage: ConnectStage { Self.stage(of: state) }

    private static func stage(of state: State) -> ConnectStage {
        switch state {
        case .idle, .dialling(.askingRelay): .resolving
        case .dialling(.opening): .connecting
        case .awaitingServerHello: .handshake
        case .awaitingServerCommit, .awaitingServerReveal, .awaitingUserConfirmation, .awaitingPairResult: .pairing
        case .ready(let streaming): streaming ? .streaming : .ready
        case .ended(_, let reached): reached
        }
    }

    var isReady: Bool {
        if case .ready = state { true } else { false }
    }

    /// From the dial until the end: the span in which the session holds a connection or is opening one.
    var isLive: Bool { phase.holdsSession }

    /// From the connection coming up until the end.
    var hasReachedTheMac: Bool {
        switch state {
        case .idle, .dialling, .ended: false
        case .awaitingServerHello, .awaitingServerCommit, .awaitingServerReveal, .awaitingUserConfirmation, .awaitingPairResult, .ready: true
        }
    }

    /// The states in which only the Mac can move things on. Waiting for the person to compare codes is not one of them.
    var awaitsTheMac: Bool {
        switch state {
        case .awaitingServerHello, .awaitingServerCommit, .awaitingServerReveal: true
        case .idle, .dialling, .awaitingUserConfirmation, .awaitingPairResult, .ready, .ended: false
        }
    }
}
