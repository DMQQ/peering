import Foundation
import RemoteCore

@testable import PeeringKit

/// One session and the screen over it, living through events and looks twice over: once told of a return by the old flag, once by the lifecycle.
struct SessionReturnWalk {
    typealias Script = SessionLifecycleScript
    typealias Origin = ReconnectChecklist.Origin

    /// One screen's cover and the indicator under it, which are made anew whenever the screen is.
    private struct Surface: Equatable {
        var cover = SessionCover()
        var recovery = LinkRecoveryIndicator()

        var origin: Origin? { cover.reconnect?.origin }
    }

    /// The first look of an episode at which the two were told differently.
    struct Disagreement: Equatable {
        let flagSays: Origin?
        let lifecycleSays: Origin?
        /// The app was in front and its return had not been handled yet.
        let wasBeforeTheReturnWasHandled: Bool
        /// The flag was still set from a return that was over: no screen was up to clear it when that return dialled nothing or gave up.
        let flagOutlivedItsReturn: Bool
    }

    private(set) var session: Script
    /// False for a screen that does not look while the app is away and meets everything at once on the return.
    private let looksWhileAway: Bool
    private(set) var isInFront = true
    private var flag = SessionReturnOldFlag()
    private var toldByFlag = Surface()
    private var toldByLifecycle = Surface()
    private var now = ContinuousClock.now
    private var lastAnswerAt: ContinuousClock.Instant?
    /// Above zero from the start: before the first picture of a launch the cover reads no flag at all.
    private var frames = 5
    private var flagOutlivedItsReturn = false
    private(set) var disagreements: [Disagreement] = []
    private(set) var looks = 0

    /// What each screen says began the reconnect it is showing, nil with none up.
    var origins: (byFlag: Origin?, byLifecycle: Origin?) { (toldByFlag.origin, toldByLifecycle.origin) }

    init(_ session: Script, looksWhileAway: Bool) {
        self.session = session
        self.looksWhileAway = looksWhileAway
        isInFront = !session.lifecycle.isAppInBackground
    }

    /// `ContentView.isRemoteScreen`, for a session the person has not stepped away from.
    private var screenIsUp: Bool {
        let lifecycle = session.lifecycle
        if lifecycle.isBeingPutBack {
            return lifecycle.isComingBack && !lifecycle.hasBeenReady ? session.phase == .ready : true
        }
        switch session.phase {
        case .ready, .confirming: return true
        default: return false
        }
    }

    private func facts(returning: Bool) -> SessionCover.Facts {
        let lifecycle = session.lifecycle
        return SessionCover.Facts(
            phase: session.phase, isDialling: lifecycle.isDialling, isBeingPutBack: lifecycle.isBeingPutBack,
            isComingBack: lifecycle.isComingBack, isReturningFromBackground: returning, isUnderConnectingScreen: false,
            isUnderRelaunchCover: false, isInFront: isInFront, framesArrived: frames, drawsNoPicture: false, isStalled: false,
            canMoveToRelay: false, attempt: lifecycle.reconnectAttempt, overRelay: nil, lastAnswerAt: lastAnswerAt
        )
    }

    /// The screen meets the session as it stands, then again whenever its indicator asked to be looked at later.
    private mutating func look() {
        guard isInFront || looksWhileAway else { return }
        guard screenIsUp else {
            toldByFlag = Surface()
            toldByLifecycle = Surface()
            if flag.isSet, !session.lifecycle.isBeingPutBack { flagOutlivedItsReturn = true }
            return
        }
        var recheck: ContinuousClock.Instant? = now + .seconds(1)
        var rechecks = 0
        while let due = recheck, rechecks < 4 {
            now = due
            rechecks += 1
            recheck = lookOnce()
        }
    }

    private mutating func lookOnce() -> ContinuousClock.Instant? {
        looks += 1
        // A ready session answers and draws.
        if session.phase == .ready {
            frames += 1
            lastAnswerAt = now
        }
        let agreedBefore = toldByFlag.origin == toldByLifecycle.origin
        let lifecycle = session.lifecycle
        let first = toldByFlag.cover.update(facts(returning: flag.isSet), recovery: &toldByFlag.recovery, now: now)
        let second = toldByLifecycle.cover.update(
            facts(returning: lifecycle.isReturningFromBackground), recovery: &toldByLifecycle.recovery, now: now
        )
        flag.screenLooked(phase: session.phase, isBeingPutBack: lifecycle.isBeingPutBack, isDialling: lifecycle.isDialling)
        if agreedBefore, toldByFlag.origin != toldByLifecycle.origin {
            disagreements.append(Disagreement(
                flagSays: toldByFlag.origin, lifecycleSays: toldByLifecycle.origin,
                wasBeforeTheReturnWasHandled: lifecycle.isAppInBackground && isInFront, flagOutlivedItsReturn: flagOutlivedItsReturn
            ))
        }
        if !flag.isSet { flagOutlivedItsReturn = false }
        return [first, second].compactMap { $0 }.min()
    }

    // MARK: - Steps

    /// Something happens to the session with the app where it is, and the screen sees it.
    mutating func happens(_ step: @Sendable (inout Script) -> Void) {
        step(&session)
        look()
    }

    mutating func goesToTheBackground() {
        isInFront = false
        happens { $0.send(.appEnteredBackground, after: 1) }
    }

    /// The app comes to the front and dials at once: `enteringForeground()` with a local route already known.
    mutating func returnsAtOnce(canDialNow: Bool) {
        guard !isInFront else { return }
        comesToTheFront()
        happens { $0.send(.appReturned(canDialNow: canDialNow), after: 0) }
    }

    /// The app comes to the front and waits `SessionModel.localMacGrace` before it dials, with `meanwhile` happening in the wait.
    mutating func returnsAfterTheGrace(canDialNow: Bool, meanwhile: (@Sendable (inout Script) -> Void)? = nil) {
        guard !isInFront else { return }
        comesToTheFront()
        look()
        if let meanwhile { happens(meanwhile) }
        happens { $0.send(.appReturned(canDialNow: canDialNow), after: 0.9) }
    }

    private mutating func comesToTheFront() {
        isInFront = true
        flag.appCameToFront(phase: session.phase, userEndedDeliberately: session.lifecycle.userEndedDeliberately)
        flagOutlivedItsReturn = false
    }
}
