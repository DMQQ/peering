import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("What the log says of a session's state and of the event that moved it")
struct SessionLifecycleLogTextTests {
    typealias Script = SessionLifecycleScript

    @Test func aDialSaysWhatItIsForAndWhichOneItIs() {
        var session = Script()
        session.send(.opened(takingOver: false))
        #expect(session.lifecycle.state.logText == "dialling (starting, open dial 1)")
        session.reachesReady()
        #expect(session.lifecycle.state.logText == "ready (open dial 1)")
    }

    @Test func aWaitSaysWhichAttemptItFollows() {
        var session = Script()
        session.send(.opened(takingOver: false))
        session.reachesReady()
        session.fails()
        #expect(session.lifecycle.state.logText == "waiting (armed, attempt 1 after open dial 1)")
    }

    @Test func anEndingSaysWhoEndedIt() {
        var session = Script()
        session.send(.opened(takingOver: false))
        session.reachesReady()
        session.send(.personEnded)
        #expect(session.lifecycle.state.logText == "ended (by the person)")
    }

    @Test("a pairing code and a failure's sentence are never part of the text")
    func thePhaseIsNamedWithoutWhatItCarries() {
        let confirming = SessionLifecycle.Event.wire(.confirming(code: "482913"), dial: 2)
        #expect(confirming.logText == "wire confirming (dial 2)")
        let failed = SessionLifecycle.Event.wire(.failed("Secret sentence"), dial: 3, failure: .init(reason: .unresponsive))
        #expect(failed.logText == "wire failed: unresponsive (dial 3)")
        #expect(ClientSession.Phase.confirming(code: "482913").logName == "confirming")
    }

    @Test func eventsWithAnAnswerInThemSayIt() {
        #expect(SessionLifecycle.Event.appReturned(canDialNow: false).logText == "app returned (cannot dial now)")
        #expect(SessionLifecycle.Event.reachabilityChanged(canDialNow: true).logText == "reachability changed (can dial now)")
        #expect(SessionLifecycle.Event.opened(takingOver: true).logText == "opened, taking over")
        #expect(SessionLifecycle.Event.redialTimerFired(pictureInPictureIsActive: false).logText == "redial timer fired")
        #expect(SessionLifecycle.Event.personEnded.logText == "person ended")
    }
}
