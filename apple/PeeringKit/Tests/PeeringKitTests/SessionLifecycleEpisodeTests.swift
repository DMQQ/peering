import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

/// The episodes ``SessionCover`` and ``RelaunchCover`` tell, lived by the lifecycle that feeds them their facts.
@Suite("A session's episodes from start to end")
struct SessionLifecycleEpisodeTests {
    typealias Script = SessionLifecycleScript

    /// What the session surface would hand ``SessionCover`` at this moment.
    private func coverFacts(_ session: Script, frames: Int, answeredAt: Double? = nil) -> SessionCoverScript.Facts {
        .facts(
            session.phase, dialling: session.lifecycle.isDialling, putBack: session.lifecycle.isBeingPutBack, comingBack: session.lifecycle.isComingBack,
            frames: frames, attempt: session.lifecycle.reconnectAttempt, answeredAt: answeredAt
        )
    }

    @Test("a drop, a failed redial and a second that arrives are one run, told by the reconnecting screen alone")
    func aDropIsPutBack() {
        var session = Script.ready()
        var surface = SessionCoverScript()
        surface.look(coverFacts(session, frames: 5, answeredAt: 0), at: 1)

        session.fails(after: 2)
        #expect(session.lifecycle.isBeingPutBack)
        #expect(session.lifecycle.reconnectAttempt == 1)
        surface.look(coverFacts(session, frames: 5), at: 2)

        session.timerFires()
        surface.look(coverFacts(session, frames: 5), at: 2.3)
        session.wire(.connecting)
        session.fails(.timedOut, after: 1.5)
        #expect(session.lifecycle.reconnectAttempt == 2)
        surface.look(coverFacts(session, frames: 5), at: 4)

        session.timerFires()
        session.wire(.connecting)
        session.wire(.handshaking)
        surface.look(coverFacts(session, frames: 5), at: 5.2)
        session.wire(.ready)
        #expect(session.lifecycle.isComingBack)
        #expect(!session.lifecycle.isBeingPutBack)
        #expect(session.lifecycle.reconnectAttempt == 0)
        surface.look(coverFacts(session, frames: 5), at: 5.4)
        surface.look(coverFacts(session, frames: 6, answeredAt: 5.8), at: 5.8)
        surface.look(coverFacts(session, frames: 6, answeredAt: 5.8), at: 6.2)

        #expect(surface.screensSeen == [.reconnecting])
        #expect(surface.cover.screen == nil)
        #expect(session.dialsAsked == [.open, .resume, .resume])
        #expect(session.timerAgreesWithState)
        #expect(!session.timerWasMisused)
    }

    @Test("a drop whose every attempt fails is given up on, and a later Retry that arrives is a session again")
    func givenUpThenRetried() {
        var session = Script.gaveUp()
        #expect(session.lifecycle.hasGivenUpResuming)
        #expect(!session.lifecycle.isBeingPutBack)
        #expect(session.dialsAsked.count == 9)

        session.send(.retryPressed, after: 400)
        #expect(session.lifecycle.isBeingPutBack)
        #expect(!session.lifecycle.hasGivenUpResuming)
        session.reachesReady()
        #expect(session.lifecycle.state == .ready(.init(intent: .resume, number: 10)))
        #expect(session.timerAgreesWithState)
        #expect(!session.timerWasMisused)
    }

    @Test("a session iOS closed while the app was away is dialled on the return, through a failed attempt, until it is back")
    func aReturnFromTheBackground() {
        var session = Script.ready()
        session.send(.appEnteredBackground)
        session.send(.appEndedSession, after: 30)
        #expect(session.phase == .disconnected)
        #expect(session.lifecycle.isBeingPutBack)
        #expect(session.lifecycle.reconnectAttempt == 1)
        #expect(session.timerFires().isEmpty)

        session.send(.appReturned(canDialNow: true), after: 570)
        #expect(session.lifecycle.currentDial?.intent == .returnFromBackground)
        session.wire(.connecting)
        session.fails(.timedOut, after: 10)
        #expect(session.lifecycle.isBeingPutBack)
        #expect(session.lifecycle.reconnectAttempt == 2)
        session.timerFires()
        session.reachesReady()

        #expect(session.lifecycle.state == .ready(.init(intent: .resume, number: 3)))
        #expect(session.dialsAsked == [.open, .returnFromBackground, .resume])
        #expect(!session.timerWasMisused)
    }

    @Test("a relaunch whose first attempt fails stays one reconnect through the retry, for both covers")
    func aRelaunchFailsOnceThenSucceeds() {
        var session = Script.restoring()
        var surface = SessionCoverScript()
        var outcomes: [RelaunchCover.Outcome] = []
        func outcome() -> RelaunchCover.Outcome {
            RelaunchCover.outcome(phase: session.phase, isBeingPutBack: session.lifecycle.isBeingPutBack)
        }

        session.wire(.connecting)
        outcomes.append(outcome())
        surface.look(coverFacts(session, frames: 0), at: 0)
        #expect(RelaunchCover.leavesAtCap(failureIsShown: false, attempt: session.lifecycle.reconnectAttempt))

        session.fails(.timedOut, after: 8)
        outcomes.append(outcome())
        surface.look(coverFacts(session, frames: 0), at: 8)
        #expect(!RelaunchCover.leavesAtCap(failureIsShown: false, attempt: session.lifecycle.reconnectAttempt))
        #expect(!session.lifecycle.hasBeenReady)

        session.timerFires()
        session.wire(.connecting)
        session.wire(.handshaking)
        outcomes.append(outcome())
        surface.look(coverFacts(session, frames: 0), at: 9.3)
        session.wire(.ready)
        outcomes.append(outcome())
        surface.look(coverFacts(session, frames: 0), at: 9.5)
        #expect(surface.cover.screen == .reconnecting)
        surface.look(coverFacts(session, frames: 1, answeredAt: 10), at: 10)
        surface.look(coverFacts(session, frames: 1, answeredAt: 10), at: 10.3)

        #expect(outcomes == [.underWay, .underWay, .underWay, .ready])
        #expect(surface.screensSeen == [.reconnecting])
        #expect(surface.cover.screen == nil)
        #expect(session.dialsAsked == [.restore, .resume])
    }

    @Test("a Mac that comes back while it is watched for returns with no screen over it at any point, through a failed ask and the one that arrives")
    func aWatchedMacReturnsQuietly() {
        var session = Script.gaveUp()
        var surface = SessionCoverScript()
        surface.look(coverFacts(session, frames: 5), at: 0)

        session.timerFires()
        surface.look(coverFacts(session, frames: 5), at: 6)
        session.wire(.connecting)
        surface.look(coverFacts(session, frames: 5), at: 6.2)
        session.fails(.timedOut, after: 5)
        surface.look(coverFacts(session, frames: 5), at: 11)
        #expect(RelaunchCover.outcome(phase: session.phase, isBeingPutBack: session.lifecycle.isBeingPutBack) == .failed("The Mac stopped answering."))

        session.timerFires()
        session.wire(.connecting)
        session.wire(.handshaking)
        surface.look(coverFacts(session, frames: 5), at: 17.3)
        session.wire(.ready)
        surface.look(coverFacts(session, frames: 5), at: 17.5)
        surface.look(coverFacts(session, frames: 6, answeredAt: 17.9), at: 17.9)

        #expect(surface.screensSeen.isEmpty)
        #expect(session.phase == .ready)
        #expect(session.dialsAsked.suffix(2) == [.resume, .resume])
        #expect(session.timerAgreesWithState)
    }

    @Test("a first connection is told by the connecting sequence, never as a reconnect")
    func aFirstConnectionIsNotAReconnect() {
        var session = Script.opening()
        var surface = SessionCoverScript()
        session.reachesReady()
        surface.look(coverFacts(session, frames: 0), at: 0)
        #expect(surface.cover.screen == .connecting)
        #expect(!session.lifecycle.isComingBack)
    }

    @Test("a version mismatch met by a redial ends the run with the failure shown, and the next launch does not open on that Mac")
    func aVersionMismatchIsNotRetried() {
        var session = Script.waitingAfterDrop()
        session.timerFires()
        session.wire(.connecting)
        session.wire(.handshaking)
        let effects = session.fails(.protocolMismatch)
        #expect(effects.contains(.setRestoresAtLaunch(false)))
        #expect(!effects.contains { if case .scheduleRedial = $0 { true } else { false } })
        #expect(RelaunchCover.outcome(phase: session.phase, isBeingPutBack: session.lifecycle.isBeingPutBack) == .failed("The Mac stopped answering."))
        #expect(session.send(.appReturned(canDialNow: true), after: 60).isEmpty)
        #expect(session.dialsAsked == [.open, .resume])
    }

    @Test("one Mac's failure, redial and arrival leave the other Mac's session exactly as it was")
    func twoMacsDoNotShareALifecycle() {
        var first = Script.waitingAfterDrop()
        var second = Script.ready()
        first.timerFires()
        let firstMidDial = first.lifecycle

        second.fails(after: 1)
        #expect(second.lifecycle.isReconnecting)
        #expect(second.lifecycle.reconnectAttempt == 1)
        #expect(second.phase == Script.dropped)
        #expect(first.lifecycle == firstMidDial)

        let secondWaiting = second.lifecycle
        first.wire(.connecting)
        first.fails(.timedOut)
        first.timerFires()
        first.reachesReady()
        #expect(first.lifecycle.reconnectAttempt == 0)
        #expect(second.lifecycle == secondWaiting)
        #expect(second.lifecycle.reconnectAttempt == 1)
    }

    @Test("a Mac the person opens while another Mac's redial is in flight is theirs, not one more thing coming back")
    func aTapDuringAnotherMacsRedial() {
        var first = Script.waitingAfterDrop()
        first.timerFires()
        var second = Script()
        second.send(.opened(takingOver: false))
        #expect(first.lifecycle.isComingBack)
        #expect(!second.lifecycle.isComingBack)
        #expect(!second.lifecycle.isBeingPutBack)
        second.wire(.connecting)
        second.fails(.refused)
        #expect(second.lifecycle.state == .ended(.failed(.refused), hasBeenReady: false, attempt: 0))
        #expect(first.lifecycle.isBeingPutBack)
    }
}
