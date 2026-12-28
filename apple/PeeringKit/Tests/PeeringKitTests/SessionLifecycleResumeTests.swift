import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("Whether a session that had been ready is up or on its way back up")
struct SessionLifecycleResumeTests {
    typealias Script = SessionLifecycleScript

    @Test("a drop with a redial armed is a resume, and stays one through the dial the ladder makes")
    func aDropBeingRedialledIsAResume() {
        var session = Script.waitingAfterDrop()
        #expect(session.lifecycle.isResumingAfterDrop)

        // Between the dial being asked for and its wire's first phase: answering no here flickered the picker in and out.
        session.timerFires()
        #expect(session.lifecycle.isResumingAfterDrop)
        session.wire(.connecting)
        session.wire(.handshaking)
        #expect(session.lifecycle.isResumingAfterDrop)
        session.wire(.ready)
        #expect(session.lifecycle.isResumingAfterDrop)
    }

    @Test("a connection being made for the first time is not a resume", arguments: [Script.opening(), .restoring(), .waitingAfterFailedRestore()])
    func aFirstConnectionIsNotAResume(session: Script) {
        var session = session
        #expect(!session.lifecycle.isResumingAfterDrop)
        session.wire(.connecting)
        #expect(!session.lifecycle.isResumingAfterDrop)
    }

    @Test("a session the person ended is not a resume, also when a redial was armed as they ended it")
    func aSessionThePersonEndedIsNotAResume() {
        #expect(!Script.endedByPerson().lifecycle.isResumingAfterDrop)

        var waiting = Script.waitingAfterDrop()
        waiting.send(.personEnded)
        #expect(!waiting.lifecycle.isResumingAfterDrop)

        var dialling = Script.waitingAfterDrop()
        dialling.timerFires()
        dialling.wire(.connecting)
        dialling.send(.personEnded)
        #expect(!dialling.lifecycle.isResumingAfterDrop)
    }

    @Test("a ladder that has given up is not a resume: nothing is coming, so a kept picture would stay for good")
    func aLadderThatGaveUpIsNotAResume() {
        let session = Script.gaveUp()
        #expect(session.lifecycle.hasGivenUpResuming)
        #expect(!session.lifecycle.isResumingAfterDrop)
    }

    @Test("a failure no redial can cure is not a resume")
    func aTerminalFailureIsNotAResume() {
        var session = Script.ready()
        session.fails(.protocolMismatch)
        #expect(!session.lifecycle.isReconnecting)
        #expect(!session.lifecycle.isResumingAfterDrop)
    }
}
