import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("Who shows the goodbye of a wire this end closed")
struct SessionLifecycleGoodbyeTests {
    typealias Script = SessionLifecycleScript

    @Test("the wire's own goodbye is no longer the session's to show, so the end is told once by whoever closed it", arguments: [
        SessionLifecycle.Event.personEnded, .appEndedSession,
    ])
    func aSessionThisEndClosedDoesNotShowItsWiresGoodbye(event: SessionLifecycle.Event) {
        var session = Script.ready()
        let closed = session.lifecycle.dialNumber
        session.send(event)
        #expect(!session.lifecycle.showsPhase(ofDial: closed))
    }

    @Test("a dial closed for never answering is told by the close, and its wire's goodbye is not shown after it")
    func aDialClosedByItsWindowDoesNotShowItsWiresGoodbye() {
        var session = Script.waitingAfterDrop()
        session.timerFires()
        session.wire(.connecting)
        let closed = session.lifecycle.dialNumber
        #expect(session.send(.reconnectWindowChecked, after: 90).contains(.closeDial))
        #expect(session.phase == .disconnected)
        #expect(!session.lifecycle.showsPhase(ofDial: closed))
    }
}
