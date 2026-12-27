import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("How a session ends, and what can no longer move it once it has")
struct SessionLifecycleEndingTests {
    typealias Script = SessionLifecycleScript

    /// Everything that puts a session back when it is owed, none of which may touch one that is over.
    private static let nudges: [SessionLifecycle.Event] = [
        .redialTimerFired(pictureInPictureIsActive: true), .appReturned(canDialNow: true), .reachabilityChanged(canDialNow: true),
        .retryPressed, .reconnectWindowChecked, .appEndedSession, .handedOver, .dialUnavailable, .restoredAtLaunch,
    ]

    @Test("the person ending a session that is up takes the card down and leaves nothing running")
    func thePersonEndsAReadySession() {
        var session = Script.ready()
        #expect(session.send(.personEnded) == [.tellActivity(.ended)])
        #expect(session.lifecycle.state == .ended(.byPerson, hasBeenReady: true, attempt: 0))
        #expect(session.lifecycle.userEndedDeliberately)
        #expect(!session.lifecycle.isLive)
    }

    @Test("the person ending a session that is waiting on its ladder cancels the wait")
    func thePersonEndsAWait() {
        var session = Script.waitingAfterDrop()
        #expect(session.send(.personEnded) == [.cancelRedial, .tellActivity(.ended)])
        #expect(!session.lifecycle.isReconnecting)
        #expect(!session.lifecycle.isBeingPutBack)
        #expect(session.timerAgreesWithState)
    }

    @Test("the person ending a session that was given up on stops the watch for its Mac")
    func thePersonEndsAGivenUpSession() {
        var session = Script.gaveUp()
        #expect(session.send(.personEnded) == [.cancelRedial, .tellActivity(.ended)])
        #expect(!session.lifecycle.hasGivenUpResuming)
        #expect(session.timerAgreesWithState)
    }

    @Test(
        "a session the person ended is moved by nothing but the person opening it again",
        arguments: [Script.endedByPerson()], nudges
    )
    func nothingPutsBackWhatThePersonEnded(start: Script, nudge: SessionLifecycle.Event) {
        var session = start
        #expect(session.send(nudge, after: 5).isEmpty)
        #expect(session.lifecycle.state == start.lifecycle.state)
    }

    @Test("a failure that arrives after the person ended the session changes nothing, not even the phase shown")
    func aLateFailureAfterADeliberateEnd() {
        var session = Script.ready()
        session.send(.personEnded)
        let ended = session.lifecycle
        #expect(session.fails(.transport, after: 2).isEmpty)
        #expect(session.wire(.ready).isEmpty)
        #expect(session.lifecycle == ended)
        #expect(session.phase == .disconnected)
        #expect(!session.timerIsRunning)
    }

    @Test("a Mac that says it is stopping ends the session, and the failure that follows arms nothing")
    func aMacAskingToStopIsNotRetried() {
        var session = Script.ready()
        #expect(session.send(.macAskedToStop) == [.tellActivity(.ended)])
        #expect(session.lifecycle.state == .ended(.byMac, hasBeenReady: true, attempt: 0))
        #expect(session.fails(.hostClosed).isEmpty)
        #expect(session.phase == Script.dropped)
        #expect(!session.lifecycle.isReconnecting)
        #expect(!session.timerIsRunning)
    }

    @Test("a Mac that asked to stop is not dialled again by anything the app does on its own", arguments: nudges)
    func nothingPutsBackAMacThatAskedToStop(nudge: SessionLifecycle.Event) {
        var session = Script.ready()
        session.send(.macAskedToStop)
        session.fails(.hostClosed)
        let ended = session.lifecycle.state
        #expect(session.send(nudge, after: 5).isEmpty)
        #expect(session.lifecycle.state == ended)
    }

    @Test("a relay refusal for a spent allowance stops a ladder that was running")
    func aSpentAllowanceStopsTheLadder() {
        var session = Script.waitingAfterDrop()
        #expect(session.send(.allowanceSpent) == [.cancelRedial, .tellActivity(.ended)])
        #expect(session.lifecycle.state == .ended(.allowanceSpent, hasBeenReady: true, attempt: 1))
        #expect(session.timerAgreesWithState)
    }

    @Test("the person's own end is not replaced by a later word from the Mac")
    func thePersonsEndStands() {
        var session = Script.endedByPerson()
        #expect(session.send(.macAskedToStop).isEmpty)
        #expect(session.send(.allowanceSpent).isEmpty)
        #expect(session.lifecycle.state == .ended(.byPerson, hasBeenReady: true, attempt: 0))
    }

    @Test("a session the app closed to put back later is owed a redial from that moment")
    func theAppEndingASessionOwesARedial() {
        var session = Script.ready()
        let effects = session.send(.appEndedSession, after: 30)
        #expect(effects == [.scheduleRedial(after: .milliseconds(250)), .tellActivity(.reconnecting)])
        #expect(session.lifecycle.isReconnecting)
        #expect(session.lifecycle.isLive)
        #expect(session.lifecycle.isBeingPutBack)
        #expect(session.lifecycle.reconnectAttempt == 1)
        #expect(session.wire(.disconnected).isEmpty)
        #expect(session.lifecycle.reconnectAttempt == 1)
    }

    @Test("a connection that failed before it was ready stays ended through everything but being opened again", arguments: nudges)
    func aFailedFirstConnectionStaysEnded(nudge: SessionLifecycle.Event) {
        var session = Script.opening()
        session.wire(.connecting)
        session.fails(.refused)
        let ended = session.lifecycle.state
        #expect(session.send(nudge, after: 5).isEmpty)
        #expect(session.lifecycle.state == ended)
    }

    @Test("nothing has happened to a Mac that was never dialled, whatever arrives")
    func anUntouchedMacStaysIdle() {
        var session = Script()
        for event in Self.nudges where event != .restoredAtLaunch {
            #expect(session.send(event).isEmpty)
        }
        #expect(session.send(.personEnded).isEmpty)
        #expect(session.send(.macAskedToStop).isEmpty)
        #expect(session.wire(.ready).isEmpty)
        #expect(session.lifecycle.state == .idle)
    }
}
