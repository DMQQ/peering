import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("Whether a session is being put back because the app came back")
struct SessionLifecycleReturnTests {
    typealias Script = SessionLifecycleScript

    @Test("a session iOS closed while the app was away is returning before its dial is made, through that dial, and until it is ready")
    func aSessionClosedWhileAwayIsReturning() {
        var session = Script.heldWhileAway()
        #expect(session.lifecycle.isReturningFromBackground)

        session.send(.appReturned(canDialNow: true), after: 570)
        #expect(session.lifecycle.currentDial?.intent == .returnFromBackground)
        #expect(session.lifecycle.isReturningFromBackground)

        session.wire(.connecting)
        session.wire(.handshaking)
        #expect(session.lifecycle.isReturningFromBackground)
        session.wire(.ready)
        #expect(!session.lifecycle.isReturningFromBackground)
    }

    @Test("a drop found while the app is away is returning while its wait still runs")
    func aDropWhileAwayIsReturning() {
        var session = Script.ready()
        session.send(.appEnteredBackground)
        session.fails(after: 5)
        #expect(session.lifecycle.nextReconnectAt != nil)
        #expect(session.lifecycle.isReturningFromBackground)
    }

    @Test("the return lasts through a failed dial and the plain resume after it")
    func theReturnLastsThroughItsLadder() {
        var session = Script.heldWhileAway()
        session.send(.appReturned(canDialNow: true), after: 570)
        session.wire(.connecting)
        session.fails(.timedOut, after: 10)
        #expect(session.lifecycle.isReconnecting)
        #expect(session.lifecycle.isReturningFromBackground)

        session.timerFires()
        #expect(session.lifecycle.currentDial?.intent == .resume)
        #expect(session.lifecycle.isReturningFromBackground)
    }

    @Test("a return that may not dial yet is still the return when its wait runs out")
    func aReturnOutOfReachIsStillTheReturn() {
        var session = Script.ready()
        session.send(.appEnteredBackground)
        session.fails(after: 5)
        #expect(session.send(.appReturned(canDialNow: false), after: 0.1).isEmpty)
        #expect(session.lifecycle.isReturningFromBackground)

        session.timerFires()
        #expect(session.lifecycle.currentDial?.intent == .resume)
        #expect(session.lifecycle.isReturningFromBackground)
    }

    @Test("a dial in flight when the app comes back is the return")
    func aDialInFlightAtTheReturnIsTheReturn() {
        var session = Script.waitingAfterDrop()
        session.send(.appEnteredBackground)
        session.send(.reachabilityChanged(canDialNow: true), after: 1)
        #expect(session.lifecycle.currentDial?.intent == .resume)
        #expect(session.send(.appReturned(canDialNow: true), after: 1).isEmpty)
        #expect(session.lifecycle.isReturningFromBackground)
    }

    @Test("a session the return put back that later drops in use is a plain drop")
    func aDropAfterAReturnIsNotAReturn() {
        var session = Script.heldWhileAway()
        session.send(.appReturned(canDialNow: true), after: 570)
        session.reachesReady()
        #expect(session.lifecycle.state == .ready(.init(intent: .returnFromBackground, number: 2)))

        session.fails(after: 60)
        #expect(session.lifecycle.isReconnecting)
        #expect(!session.lifecycle.isReturningFromBackground)
    }

    @Test("a Mac given up on is dialled on the return as a return")
    func aMacGivenUpOnReturns() {
        var session = Script.gaveUp()
        session.send(.appEnteredBackground)
        #expect(!session.lifecycle.isReturningFromBackground)
        session.send(.appReturned(canDialNow: true), after: 60)
        #expect(session.lifecycle.isReturningFromBackground)
    }

    @Test("a drop in front of the person is not a return, at any rung")
    func aDropInUseIsNotAReturn() {
        var session = Script.waitingAfterDrop()
        #expect(!session.lifecycle.isReturningFromBackground)
        session.timerFires()
        #expect(session.lifecycle.currentDial?.intent == .resume)
        #expect(!session.lifecycle.isReturningFromBackground)
    }

    @Test("a connection the person opens is not a return")
    func anOpenedConnectionIsNotAReturn() {
        #expect(!Script.opening().lifecycle.isReturningFromBackground)
        #expect(!Script.restoring().lifecycle.isReturningFromBackground)
    }

    @Test("the return is over once the session is ready or nothing is coming back")
    func theReturnEnds() {
        var arrived = Script.heldWhileAway()
        arrived.send(.appReturned(canDialNow: true), after: 570)
        arrived.reachesReady()
        #expect(!arrived.lifecycle.isReturningFromBackground)

        var refused = Script.heldWhileAway()
        refused.send(.appReturned(canDialNow: true), after: 570)
        refused.wire(.connecting)
        refused.fails(.protocolMismatch)
        #expect(!refused.lifecycle.isBeingPutBack)
        #expect(!refused.lifecycle.isReturningFromBackground)

        var closed = Script.heldWhileAway()
        closed.send(.personEnded)
        #expect(!closed.lifecycle.isReturningFromBackground)
    }

    @Test("a ready session is not returning, away or in front")
    func aReadySessionIsNotReturning() {
        var session = Script.ready()
        session.send(.appEnteredBackground)
        #expect(!session.lifecycle.isReturningFromBackground)
        session.send(.appReturned(canDialNow: true), after: 5)
        #expect(!session.lifecycle.isReturningFromBackground)
    }
}
