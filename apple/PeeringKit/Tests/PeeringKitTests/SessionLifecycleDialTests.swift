import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("A session's dials, and what their outcome moves it to")
struct SessionLifecycleDialTests {
    typealias Script = SessionLifecycleScript

    @Test("a Mac the person opens is dialled as theirs, and is an open Mac from that moment")
    func openingDialsAsThePersons() {
        var session = Script()
        let effects = session.send(.opened(takingOver: false))
        #expect(effects == [.dial(.init(intent: .open, number: 1)), .tellActivity(.connecting)])
        #expect(session.lifecycle.isLive)
        #expect(!session.lifecycle.isComingBack)
        #expect(!session.lifecycle.isBeingPutBack)
        #expect(!session.lifecycle.hasBeenReady)
        #expect(session.lifecycle.reconnectingSince == nil)
    }

    @Test("a take-over is carried by its own dial and by no later one")
    func aTakeOverBelongsToOneDial() {
        var session = Script()
        session.send(.opened(takingOver: true))
        #expect(session.lifecycle.takesOver)
        session.reachesReady()
        #expect(session.lifecycle.takesOver)
        session.fails()
        session.timerFires()
        #expect(session.lifecycle.currentDial?.intent == .resume)
        #expect(!session.lifecycle.takesOver)
    }

    @Test("a relaunch putting the last Mac back is the app's own dial from its first moment, with its window running")
    func aRestoreIsTheAppsOwn() {
        var session = Script()
        let effects = session.send(.restoredAtLaunch)
        #expect(effects == [.dial(.init(intent: .restore, number: 1)), .tellActivity(.reconnecting)])
        #expect(session.lifecycle.isComingBack)
        #expect(session.lifecycle.isBeingPutBack)
        #expect(!session.lifecycle.hasBeenReady)
        #expect(session.lifecycle.reconnectingSince == session.now.instant)
    }

    @Test("a restore is only for a Mac that has no session yet")
    func aRestoreNeedsAnUntouchedMac() {
        var session = Script.ready()
        let before = session.lifecycle
        #expect(session.send(.restoredAtLaunch).isEmpty)
        #expect(session.lifecycle == before)
    }

    @Test("the wire's steps move a dial forward without telling anyone")
    func theWireMovesADialForward() {
        var session = Script.opening()
        #expect(session.wire(.connecting).isEmpty)
        #expect(session.lifecycle.state == .dialling(.reaching, .init(dial: .init(intent: .open, number: 1), hasBeenReady: false, attempt: 0)))
        #expect(session.wire(.handshaking).isEmpty)
        #expect(session.wire(.confirming(code: "123456")).isEmpty)
        if case .dialling(let progress, _) = session.lifecycle.state { #expect(progress == .confirming) } else { Issue.record("not dialling") }
    }

    @Test("arriving at ready makes the next launch open on this Mac and clears the count of attempts")
    func arrivingAtReady() {
        var session = Script.waitingAfterDrop()
        session.timerFires()
        session.wire(.connecting)
        let effects = session.wire(.ready)
        #expect(effects == [.setRestoresAtLaunch(true), .tellActivity(.active)])
        #expect(session.lifecycle.state == .ready(.init(intent: .resume, number: 2)))
        #expect(session.lifecycle.reconnectAttempt == 0)
        #expect(session.lifecycle.reconnectingSince == nil)
        #expect(session.lifecycle.isComingBack)
        #expect(!session.lifecycle.isBeingPutBack)
    }

    @Test("a Mac that is open or on its way back is not dialled again by a tap", arguments: [Script.opening(), .ready(), .waitingAfterDrop()])
    func anOpenMacIsNotDialledTwice(start: Script) {
        var session = start
        #expect(session.send(.opened(takingOver: false)).isEmpty)
        #expect(session.lifecycle == start.lifecycle)
    }

    @Test("opening a Mac whose session is over starts it afresh, with nothing kept from the one before")
    func openingAfterTheEndStartsOver() {
        var session = Script.gaveUp()
        #expect(session.lifecycle.reconnectAttempt == 8)
        let effects = session.send(.opened(takingOver: false))
        #expect(effects == [.cancelRedial, .clearCarriedState, .dial(.init(intent: .open, number: 10)), .tellActivity(.connecting)])
        #expect(!session.lifecycle.hasBeenReady)
        #expect(session.lifecycle.reconnectAttempt == 0)
        #expect(session.lifecycle.gaveUpAt == nil)
        #expect(!session.lifecycle.isComingBack)
    }

    @Test("opening a Mac again starts the count of bad endings over")
    func openingResetsTheDropStreak() {
        var session = Script.ready()
        session.fails(.unresponsive, ran: 20, picture: 5)
        #expect(session.lifecycle.dropStreak.count == 1)
        session.send(.personEnded)
        session.send(.opened(takingOver: false))
        #expect(session.lifecycle.dropStreak.count == 0)
    }

    @Test("a session moved onto another path is one being put back, on a new dial")
    func aHandoverIsBeingPutBack() {
        var session = Script.ready()
        let effects = session.send(.handedOver)
        #expect(effects == [.dial(.init(intent: .handover, number: 2)), .tellActivity(.reconnecting)])
        #expect(session.lifecycle.hasBeenReady)
        #expect(session.lifecycle.isBeingPutBack)
        #expect(session.lifecycle.isComingBack)
    }

    @Test("a session with no wire up or in flight is not handed over, and its wait is left to run")
    func onlyASessionOnAWireIsHandedOver() {
        for start in [Script.waitingAfterDrop(), Script.gaveUp(), Script.waitingAfterFailedRestore()] {
            var session = start
            #expect(session.lifecycle.currentDial == nil)
            #expect(session.send(.handedOver).isEmpty)
            #expect(session.lifecycle == start.lifecycle)
        }
    }

    @Test("a dial replaced by a handover no longer speaks for the session")
    func aReplacedDialIsNotHeard() {
        var session = Script.opening()
        session.wire(.connecting)
        session.send(.handedOver)
        let after = session.lifecycle
        #expect(session.wire(.disconnected, dial: 1).isEmpty)
        #expect(session.fails(dial: 1).isEmpty)
        #expect(session.lifecycle == after)
        #expect(session.phase == .idle)
    }

    @Test("a drop in use arms the first rung of the short ladder and says the session is being put back")
    func aDropArmsTheLadder() {
        var session = Script.ready()
        let effects = session.fails(after: 40)
        #expect(effects == [.scheduleRedial(after: .milliseconds(250)), .tellActivity(.reconnecting)])
        #expect(session.lifecycle.isReconnecting)
        #expect(session.lifecycle.reconnectAttempt == 1)
        #expect(session.lifecycle.nextReconnectAt == session.now.date.addingTimeInterval(0.25))
        #expect(session.lifecycle.reconnectingSince == session.now.instant)
        #expect(session.lifecycle.isBeingPutBack)
        #expect(session.lifecycle.isLive)
        #expect(!session.lifecycle.isComingBack)
    }

    @Test("a session that ends without a failure is put back like a drop")
    func aQuietEndIsPutBack() {
        var session = Script.ready()
        #expect(session.wire(.disconnected) == [.scheduleRedial(after: .milliseconds(250)), .tellActivity(.reconnecting)])
    }

    @Test("a connection the person opened that fails before it is ready has ended, with its failure to read")
    func aFailedFirstConnectionHasEnded() {
        var session = Script.opening()
        session.wire(.connecting)
        let effects = session.fails(.timedOut)
        #expect(effects == [.tellActivity(.lost)])
        #expect(session.lifecycle.state == .ended(.failed(.timedOut), hasBeenReady: false, attempt: 0))
        #expect(!session.lifecycle.isReconnecting)
        #expect(!session.lifecycle.isLive)
        #expect(!session.timerIsRunning)
    }

    @Test("a failed attempt of a session that had been ready takes the next rung")
    func aFailedRedialTakesTheNextRung() {
        var session = Script.waitingAfterDrop()
        session.timerFires()
        session.wire(.connecting)
        #expect(session.fails(.timedOut) == [.scheduleRedial(after: .milliseconds(750))])
        #expect(session.lifecycle.reconnectAttempt == 2)
        #expect(session.lifecycle.isComingBack)
    }

    @Test("a relaunch whose attempt fails is retried on the long ladder, still as the app's own")
    func aFailedRestoreIsRetried() {
        var session = Script.restoring()
        session.wire(.connecting)
        #expect(session.fails(.timedOut) == [.scheduleRedial(after: .seconds(1))])
        #expect(session.lifecycle.reconnectAttempt == 1)
        #expect(session.lifecycle.isBeingPutBack)
        #expect(session.lifecycle.isComingBack)
        #expect(!session.lifecycle.isLive)
    }

    @Test(
        "a failure another dial cannot fix ends the session at once, also after it had been ready",
        arguments: ClientSession.FailureReason.allCases.filter(SessionResume.isTerminal)
    )
    func aTerminalFailureIsNotRetried(reason: ClientSession.FailureReason) {
        var session = Script.waitingAfterDrop()
        session.timerFires()
        session.wire(.connecting)
        let effects = session.fails(reason)
        #expect(effects == [.setRestoresAtLaunch(false), .tellActivity(.lost)])
        #expect(session.lifecycle.state == .ended(.failed(reason), hasBeenReady: true, attempt: 1))
        #expect(!session.timerIsRunning)
    }

    @Test("a redial that cannot be made, because nothing reaches the Mac, takes the next rung")
    func aDialThatCannotBeMadeCostsARung() {
        var session = Script.waitingAfterDrop()
        session.timerFires()
        #expect(session.send(.dialUnavailable) == [.scheduleRedial(after: .milliseconds(750))])
        #expect(session.lifecycle.reconnectAttempt == 2)
        #expect(session.phase == Script.dropped)
    }

    @Test("a dial the app announced is certain, so word that a dial could not be made is not about it", arguments: [
        SessionLifecycle.Event.opened(takingOver: false), .restoredAtLaunch, .handedOver,
    ])
    func anAnnouncedDialIsNotUndone(announcement: SessionLifecycle.Event) {
        var session = announcement == .handedOver ? Script.ready() : Script()
        session.send(announcement)
        let dialling = session.lifecycle
        #expect(session.send(.dialUnavailable).isEmpty)
        #expect(session.lifecycle == dialling)
    }

    @Test("a session that comes up and dies the same way three times running stops being put back")
    func aSessionThatKeepsDroppingStops() {
        var session = Script.ready()
        for _ in 0..<2 {
            session.fails(.unresponsive, ran: 20, picture: 5)
            session.timerFires()
            session.reachesReady()
        }
        let effects = session.fails(.unresponsive, ran: 20, picture: 5)
        #expect(effects == [.setRestoresAtLaunch(false), .tellActivity(.lost)])
        #expect(session.lifecycle.state == .ended(.keepsDropping, hasBeenReady: true, attempt: 0))
        #expect(!session.lifecycle.isComingBack)
    }
}
