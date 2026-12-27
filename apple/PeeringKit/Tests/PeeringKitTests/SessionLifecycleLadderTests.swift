import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("A session waiting on its ladder: the timer, the background, the window and giving up")
struct SessionLifecycleLadderTests {
    typealias Script = SessionLifecycleScript

    private let quiet = SessionLifecycle.Event.redialTimerFired(pictureInPictureIsActive: false)

    @Test("the wait running out with the app in front dials as a resume, and no redial is owed any more")
    func theTimerDials() {
        var session = Script.waitingAfterDrop()
        #expect(session.timerFires() == [.dial(.init(intent: .resume, number: 2))])
        #expect(!session.lifecycle.isReconnecting)
        #expect(session.lifecycle.nextReconnectAt == nil)
        #expect(session.lifecycle.reconnectAttempt == 1)
        #expect(session.lifecycle.isBeingPutBack)
        #expect(session.lifecycle.isComingBack)
    }

    @Test("the wait running out while the app is away dials nothing and leaves the redial owed")
    func theTimerHoldsInTheBackground() {
        var session = Script.ready()
        session.send(.appEnteredBackground)
        session.fails()
        #expect(session.timerFires().isEmpty)
        #expect(session.lifecycle.isReconnecting)
        #expect(session.lifecycle.nextReconnectAt == nil)
        #expect(session.lifecycle.isBeingPutBack)
        #expect(session.timerAgreesWithState)
    }

    @Test("Picture in Picture keeps the app drawing, so the timer dials from the background")
    func theTimerDialsUnderPictureInPicture() {
        var session = Script.ready()
        session.send(.appEnteredBackground)
        session.fails()
        #expect(session.timerFires(pictureInPicture: true) == [.dial(.init(intent: .resume, number: 2))])
    }

    @Test("coming back to the front dials a redial that was owed, and measures its window from the return")
    func theReturnDialsWhatWasOwed() {
        var session = Script.heldWhileAway()
        let effects = session.send(.appReturned(canDialNow: false), after: 600)
        #expect(effects == [.dial(.init(intent: .returnFromBackground, number: 2))])
        #expect(session.lifecycle.reconnectingSince == session.now.instant)
        session.wire(.connecting)
        #expect(session.send(.reconnectWindowChecked, after: 1).isEmpty)
        #expect(!session.lifecycle.hasGivenUpResuming)
    }

    @Test("coming back to the front cuts a running wait short only when the Mac can be dialled")
    func theReturnCutsAWaitShort() {
        var reachable = Script.waitingAfterDrop()
        #expect(reachable.send(.appReturned(canDialNow: true), after: 5) == [.cancelRedial, .dial(.init(intent: .returnFromBackground, number: 2))])

        var unreachable = Script.waitingAfterDrop()
        #expect(unreachable.send(.appReturned(canDialNow: false), after: 5).isEmpty)
        #expect(unreachable.lifecycle.nextReconnectAt != nil)
        #expect(unreachable.lifecycle.reconnectingSince == unreachable.now.instant)
    }

    @Test("a change in what reaches the Mac dials at once without using another rung")
    func aReachabilityChangeDialsEarly() {
        var session = Script.waitingAfterDrop()
        #expect(session.send(.reachabilityChanged(canDialNow: false)).isEmpty)
        #expect(session.send(.reachabilityChanged(canDialNow: true)) == [.cancelRedial, .dial(.init(intent: .resume, number: 2))])
        #expect(session.lifecycle.reconnectAttempt == 1)
    }

    @Test("Retry skips the wait, and does nothing to a session that is up or already dialling")
    func retrySkipsTheWait() {
        var waiting = Script.waitingAfterDrop()
        #expect(waiting.send(.retryPressed) == [.cancelRedial, .dial(.init(intent: .resume, number: 2))])
        #expect(waiting.send(.retryPressed).isEmpty)

        var ready = Script.ready()
        #expect(ready.send(.retryPressed).isEmpty)
        #expect(ready.lifecycle == Script.ready().lifecycle)
    }

    @Test("a run that outlasts its window is given up on while waiting, with its timer cancelled")
    func theWindowEndsAWait() {
        var session = Script.waitingAfterDrop()
        #expect(session.send(.reconnectWindowChecked, after: 89).isEmpty)
        let effects = session.send(.reconnectWindowChecked, after: 1)
        #expect(effects == [.cancelRedial, .scheduleRedial(after: .seconds(6)), .tellActivity(.lost)])
        #expect(session.lifecycle.hasGivenUpResuming)
    }

    @Test("a dial that never answers is closed when the window runs out")
    func theWindowEndsASilentDial() {
        var session = Script.waitingAfterDrop()
        session.timerFires()
        session.wire(.connecting)
        let effects = session.send(.reconnectWindowChecked, after: 90)
        #expect(effects == [.closeDial, .scheduleRedial(after: .seconds(6)), .tellActivity(.lost)])
        #expect(session.lifecycle.hasGivenUpResuming)
        #expect(session.lifecycle.currentDial == nil)
    }

    @Test("a Mac showing its pairing code has answered, so the window does not close the dial while the person types")
    func theWindowWaitsForACode() {
        var session = Script.restoring()
        session.wire(.confirming(code: "123456"))
        #expect(session.send(.reconnectWindowChecked, after: 200).isEmpty)
        #expect(session.lifecycle.currentDial != nil)
    }

    @Test("a connection the person opened has no window: its own timeout ends it")
    func aPersonsDialHasNoWindow() {
        var session = Script.opening()
        session.wire(.connecting)
        #expect(session.send(.reconnectWindowChecked, after: 200).isEmpty)
    }

    @Test("the ladder running out gives the session up: nothing is owed, nothing is coming back, and the Mac is watched for")
    func theLadderRunsOut() {
        var session = Script.waitingAfterDrop()
        for _ in 0..<7 {
            session.timerFires()
            session.wire(.connecting)
            session.fails(.timedOut)
        }
        #expect(session.lifecycle.reconnectAttempt == 8)
        session.timerFires()
        session.wire(.connecting)
        let effects = session.fails(.timedOut)
        #expect(effects == [.scheduleRedial(after: .seconds(6)), .tellActivity(.lost)])
        #expect(session.lifecycle.state == .gaveUp(.init(at: session.now.instant, hasBeenReady: true, attempt: 8, isWatchingForMac: true)))
        #expect(!session.lifecycle.isReconnecting)
        #expect(!session.lifecycle.isComingBack)
        #expect(!session.lifecycle.isBeingPutBack)
        #expect(!session.lifecycle.isLive)
        #expect(session.lifecycle.reconnectingSince == nil)
    }

    @Test("a relaunch that runs out of its ladder forgets the restore and is not watched for")
    func aRestoreRunsOut() {
        var session = Script.waitingAfterFailedRestore()
        for _ in 0..<4 {
            session.timerFires()
            session.wire(.connecting)
            session.fails(.timedOut)
        }
        session.timerFires()
        session.wire(.connecting)
        #expect(session.fails(.timedOut) == [.setRestoresAtLaunch(false), .tellActivity(.lost)])
        #expect(session.lifecycle.hasGivenUpResuming)
        #expect(!session.timerIsRunning)
        #expect(session.send(.appReturned(canDialNow: true), after: 60).isEmpty)
    }

    @Test("a Mac given up on is dialled once in a while, and a failure of that dial does not start its watch over")
    func theComebackWatchEnds() {
        var session = Script.gaveUp()
        let gaveUpAt = session.lifecycle.gaveUpAt
        #expect(session.timerFires() == [.dial(.init(intent: .resume, number: 10))])
        session.wire(.connecting)
        #expect(session.fails(.timedOut, after: 5) == [.scheduleRedial(after: .seconds(6))])
        #expect(session.lifecycle.gaveUpAt == gaveUpAt)
        #expect(session.send(quiet, after: 180).isEmpty)
        #expect(session.lifecycle.hasGivenUpResuming)
        #expect(!session.timerIsRunning)
        #expect(session.timerAgreesWithState)
    }

    @Test("the comeback watch's dials are quiet: for the length of one the session is not being put back, and the card stays on lost")
    func theComebackWatchDialsAreQuiet() {
        var session = Script.gaveUp()
        #expect(session.lifecycle.activityCard == .lost)
        session.timerFires()
        for phase in [ClientSession.Phase.connecting, .handshaking] {
            session.wire(phase)
            #expect(!session.lifecycle.isBeingPutBack)
            #expect(!session.lifecycle.isComingBack)
            #expect(session.lifecycle.activityCard == .lost)
        }
        #expect(session.wire(.ready) == [.setRestoresAtLaunch(true), .tellActivity(.active)])

        var retried = Script.gaveUp()
        retried.send(.retryPressed)
        #expect(retried.lifecycle.isBeingPutBack)
        #expect(retried.lifecycle.activityCard == .reconnecting)
    }

    @Test("the comeback watch dials nothing while the app is away and asks again later")
    func theComebackWatchWaitsForTheFront() {
        var session = Script.gaveUp()
        session.send(.appEnteredBackground)
        #expect(session.timerFires() == [.scheduleRedial(after: .seconds(6))])
        #expect(session.lifecycle.hasGivenUpResuming)
    }

    @Test("a Mac seen again while its watch lasts is dialled, and not after")
    func aMacSeenAgainIsDialled() {
        var soon = Script.gaveUp()
        let effects = soon.send(.reachabilityChanged(canDialNow: true), after: 10)
        #expect(effects == [.cancelRedial, .dial(.init(intent: .resume, number: 10))])

        var late = Script.gaveUp()
        #expect(late.send(.reachabilityChanged(canDialNow: true), after: 200).isEmpty)
    }

    @Test("Retry after giving up is one dial: a failure gives up again and opens a new watch, success is a session like any other")
    func retryAfterGivingUp() {
        var session = Script.gaveUp()
        let first = session.send(.retryPressed, after: 300)
        #expect(first == [.cancelRedial, .dial(.init(intent: .resume, number: 10)), .tellActivity(.reconnecting)])
        session.wire(.connecting)
        #expect(session.fails(.timedOut) == [.scheduleRedial(after: .seconds(6)), .tellActivity(.lost)])
        #expect(session.lifecycle.gaveUpAt == session.now.instant)

        session.send(.retryPressed, after: 20)
        session.wire(.connecting)
        #expect(session.wire(.ready) == [.setRestoresAtLaunch(true), .tellActivity(.active)])
        #expect(session.lifecycle.reconnectAttempt == 0)
        #expect(session.lifecycle.gaveUpAt == nil)
        #expect(!session.lifecycle.hasGivenUpResuming)
        #expect(session.timerAgreesWithState)
    }

    @Test("coming back to the app tries a Mac that was given up on once more, when it can be dialled")
    func theReturnTriesAGivenUpMac() {
        var session = Script.gaveUp()
        #expect(session.send(.appReturned(canDialNow: false), after: 400).isEmpty)
        let effects = session.send(.appReturned(canDialNow: true))
        #expect(effects == [.cancelRedial, .dial(.init(intent: .returnFromBackground, number: 10)), .tellActivity(.reconnecting)])
    }
}
