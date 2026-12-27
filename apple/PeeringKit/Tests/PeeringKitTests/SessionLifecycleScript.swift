import Foundation
import RemoteCore

@testable import PeeringKit

/// One Mac's lifecycle living through a run of events, holding beside it what the app holds: the phase its wire last reported and the one redial timer.
struct SessionLifecycleScript {
    typealias Event = SessionLifecycle.Event
    typealias Effect = SessionLifecycle.Effect

    static let dropped = ClientSession.Phase.failed("The Mac stopped answering.")

    var lifecycle = SessionLifecycle()
    /// What `MacSession.phase` holds.
    private(set) var phase: ClientSession.Phase = .idle
    /// What it held while every report of the current wire was shown, a comeback watch dial's included: the phase the old flags were read beside.
    private(set) var phaseUnderOldFlags: ClientSession.Phase = .idle
    private var phasesBeforeDial: (shown: ClientSession.Phase, underOldFlags: ClientSession.Phase) = (.idle, .idle)
    private var wireIsOpen = false
    private var wireHasBeenReady = false
    private(set) var timerIsRunning = false
    /// A wait asked for while one was running, or a cancel sent with none: either is a claim with no task behind it.
    private(set) var timerWasMisused = false
    private(set) var lastWait: Duration?
    private(set) var effectsSeen: [Effect] = []
    private(set) var seconds: Double = 0
    private let start = ContinuousClock.now

    var now: SessionLifecycle.Moment {
        SessionLifecycle.Moment(instant: start + .milliseconds(Int(seconds * 1000)), date: Date(timeIntervalSinceReferenceDate: seconds))
    }

    var timerAgreesWithState: Bool {
        switch lifecycle.state {
        case .waiting(.armed, _): timerIsRunning
        case .gaveUp(let gaveUp): timerIsRunning == gaveUp.isWatchingForMac
        default: !timerIsRunning
        }
    }

    var dialsAsked: [SessionLifecycle.DialIntent] {
        effectsSeen.compactMap { effect in
            if case .dial(let dial) = effect { return dial.intent }
            return nil
        }
    }

    @discardableResult
    mutating func send(_ event: Event, after wait: Double = 0) -> [Effect] {
        seconds += wait
        if case .redialTimerFired = event { timerIsRunning = false }
        let before = lifecycle
        let effects = lifecycle.handle(event, at: now)
        switch event {
        case .personEnded, .appEndedSession: show(.disconnected)
        // No wire was made, so the phase is still the one the last wire left.
        case .dialUnavailable where lifecycle.currentDial != before.currentDial: (phase, phaseUnderOldFlags) = phasesBeforeDial
        default: break
        }
        for effect in effects { perform(effect, since: before) }
        effectsSeen += effects
        return effects
    }

    /// The wire of the last dial reports, unless `dial` names an older one.
    @discardableResult
    mutating func wire(
        _ reported: ClientSession.Phase, failure: SessionLifecycle.Failure? = nil, dial: Int? = nil, after wait: Double = 0
    ) -> [Effect] {
        let number = dial ?? lifecycle.dialNumber
        if number == lifecycle.dialNumber {
            guard wireCanReport(reported) else { return [] }
            if reported == .ready { wireHasBeenReady = true }
            if !reported.holdsSession { wireIsOpen = false }
        }
        let isCurrentWire = lifecycle.showsPhase(ofDial: number)
        let before = lifecycle
        let effects = send(.wire(reported, dial: number, failure: failure), after: wait)
        if isCurrentWire {
            phaseUnderOldFlags = reported
            if lifecycle.showsWireReport(since: before) { phase = reported }
        }
        return effects
    }

    private mutating func show(_ shown: ClientSession.Phase) {
        phase = shown
        phaseUnderOldFlags = shown
    }

    /// A wire only goes forward, and says nothing more once it has failed or closed.
    private func wireCanReport(_ reported: ClientSession.Phase) -> Bool {
        guard wireIsOpen else { return false }
        switch reported {
        case .idle: return false
        case .connecting, .handshaking, .confirming: return !wireHasBeenReady
        case .ready, .failed, .disconnected: return true
        }
    }

    /// The wire fails. The defaults are a long, healthy session, which ``DropStreak`` does not count.
    @discardableResult
    mutating func fails(
        _ reason: ClientSession.FailureReason = .transport, ran: Double = 600, picture: Double = 600, dial: Int? = nil,
        after wait: Double = 0
    ) -> [Effect] {
        wire(Self.dropped, failure: .init(reason: reason, ranSeconds: ran, pictureSeconds: picture), dial: dial, after: wait)
    }

    mutating func reachesReady() {
        wire(.connecting)
        wire(.handshaking)
        wire(.ready)
    }

    /// The pending wait runs out with the app in front.
    @discardableResult
    mutating func timerFires(pictureInPicture: Bool = false) -> [Effect] {
        let wait = lastWait.map { Double($0.components.seconds) + Double($0.components.attoseconds) / 1e18 } ?? 0
        return send(.redialTimerFired(pictureInPictureIsActive: pictureInPicture), after: wait)
    }

    private mutating func perform(_ effect: Effect, since before: SessionLifecycle) {
        switch effect {
        case .dial:
            phasesBeforeDial = (phase, phaseUnderOldFlags)
            phaseUnderOldFlags = .idle
            // A comeback watch dial is made behind the failure the person read, which stays up.
            if !lifecycle.isQuietDial { phase = .idle }
            wireIsOpen = true
            wireHasBeenReady = false
        case .closeDial:
            phaseUnderOldFlags = .disconnected
            if !before.isQuietDial { phase = .disconnected }
        case .scheduleRedial(let wait):
            if timerIsRunning { timerWasMisused = true }
            timerIsRunning = true
            lastWait = wait
        case .cancelRedial:
            if !timerIsRunning { timerWasMisused = true }
            timerIsRunning = false
        case .tellActivity, .clearCarriedState, .setRestoresAtLaunch:
            break
        }
    }
}

/// Sessions part way through their lives, for a test to carry on from.
extension SessionLifecycleScript {
    static func opening() -> Self {
        var session = Self()
        session.send(.opened(takingOver: false))
        return session
    }

    static func ready() -> Self {
        var session = opening()
        session.reachesReady()
        return session
    }

    /// Ready, then dropped, with the first rung of the ladder running.
    static func waitingAfterDrop() -> Self {
        var session = ready()
        session.fails()
        return session
    }

    /// Dropped, and every rung of the ladder failed.
    static func gaveUp() -> Self {
        var session = waitingAfterDrop()
        while session.lifecycle.isReconnecting {
            session.timerFires()
            session.wire(.connecting)
            session.fails(.timedOut)
        }
        return session
    }

    static func restoring() -> Self {
        var session = Self()
        session.send(.restoredAtLaunch)
        return session
    }

    /// A relaunch whose first attempt failed, waiting on its ladder.
    static func waitingAfterFailedRestore() -> Self {
        var session = restoring()
        session.wire(.connecting)
        session.fails(.timedOut)
        return session
    }

    /// Closed by iOS while the app was away, its redial owed on the return.
    static func heldWhileAway() -> Self {
        var session = ready()
        session.send(.appEnteredBackground)
        session.send(.appEndedSession, after: 30)
        session.timerFires()
        return session
    }

    static func endedByPerson() -> Self {
        var session = ready()
        session.send(.personEnded)
        return session
    }
}
