import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("A Mac that connects and never sends its screen")
struct SessionLifecycleNoPictureTests {
    typealias Script = SessionLifecycleScript

    private static let noPicture = SessionLifecycle.Failure(reason: .videoLost, cause: .pictureNeverStarted, ranSeconds: 45)

    private static func endedWithNoPicture() -> Script {
        var session = Script.ready()
        session.wire(Script.dropped, failure: noPicture)
        return session
    }

    @Test("the session ends on its failure with no redial armed")
    func endsWithoutRedialling() {
        var session = Script.ready()
        let effects = session.wire(Script.dropped, failure: Self.noPicture)
        #expect(effects == [.setRestoresAtLaunch(false), .tellActivity(.lost)])
        #expect(session.lifecycle.state == .ended(.failed(.videoLost), hasBeenReady: true, attempt: 0))
        #expect(!session.timerIsRunning)
        #expect(!session.lifecycle.isBeingPutBack)
        #expect(session.phase == Script.dropped)
    }

    @Test("nothing the app notices on its own dials it again", arguments: [
        SessionLifecycle.Event.appReturned(canDialNow: true), .reachabilityChanged(canDialNow: true),
        .redialTimerFired(pictureInPictureIsActive: false), .reconnectWindowChecked, .retryPressed,
    ])
    func staysEnded(event: SessionLifecycle.Event) {
        var session = Self.endedWithNoPicture()
        let ended = session.lifecycle.state
        #expect(session.send(event, after: 60).isEmpty)
        #expect(session.lifecycle.state == ended)
    }

    @Test("the person opening the Mac again dials it afresh")
    func thePersonCanOpenItAgain() {
        var session = Self.endedWithNoPicture()
        let effects = session.send(.opened(takingOver: false))
        #expect(effects == [.clearCarriedState, .dial(.init(intent: .open, number: 2)), .tellActivity(.connecting)])
    }

    @Test("a redial that reaches the Mac and gets no screen ends the same way, on the ladder or after it gave up", arguments: [
        Script.waitingAfterDrop(), .gaveUp(),
    ])
    func aRedialEndsTheSameWay(start: Script) {
        var session = start
        session.timerFires()
        session.reachesReady()
        session.wire(Script.dropped, failure: Self.noPicture)
        #expect(session.lifecycle.state == .ended(.failed(.videoLost), hasBeenReady: true, attempt: 0))
        #expect(!session.timerIsRunning)
    }

    @Test("a picture lost for any other cause is still redialled")
    func anotherLostPictureIsRedialled() {
        var session = Script.ready()
        session.wire(Script.dropped, failure: .init(reason: .videoLost, cause: .videoLost, ranSeconds: 600, pictureSeconds: 600))
        #expect(session.lifecycle.isReconnecting)
        #expect(session.timerIsRunning)
    }
}
