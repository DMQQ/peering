import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("A dial the comeback watch makes is quiet until it arrives")
struct SessionLifecycleQuietDialTests {
    typealias Script = SessionLifecycleScript

    private static let timedOut = ClientSession.Phase.failed("The Mac did not answer in time.")

    /// Given up on, with the watch's first dial made.
    private func watchDialling() -> Script {
        var session = Script.gaveUp()
        session.timerFires()
        return session
    }

    @Test("it is no open Mac and no dial in sight, where a dial the person retried is both")
    func aQuietDialIsNoOpenMac() {
        var session = watchDialling()
        for phase in [ClientSession.Phase.connecting, .handshaking] {
            #expect(session.lifecycle.isQuietDial)
            #expect(!session.lifecycle.isLive)
            #expect(!session.lifecycle.isDialling)
            session.wire(phase)
        }
        #expect(session.lifecycle.isQuietDial)

        var retried = Script.gaveUp()
        retried.send(.retryPressed)
        #expect(!retried.lifecycle.isQuietDial)
        #expect(retried.lifecycle.isLive)
        #expect(retried.lifecycle.isDialling)
    }

    @Test("nothing it reports on the way is shown, and neither is its failure: the failure the person read stays as it was")
    func aQuietDialShowsNothing() {
        var session = Script.gaveUp()
        #expect(session.phase == Script.dropped)
        session.timerFires()
        #expect(session.phase == Script.dropped)
        session.wire(.connecting)
        session.wire(.handshaking)
        #expect(session.phase == Script.dropped)
        session.wire(Self.timedOut, failure: .init(reason: .timedOut))
        #expect(session.phase == Script.dropped)
        #expect(session.lifecycle.hasGivenUpResuming)
        #expect(session.timerAgreesWithState)
    }

    @Test("its arrival is shown, and the session is an open Mac the app put back")
    func aQuietDialArrives() {
        var session = watchDialling()
        session.wire(.connecting)
        session.wire(.ready)
        #expect(session.phase == .ready)
        #expect(session.lifecycle.isLive)
        #expect(session.lifecycle.isComingBack)
        #expect(!session.lifecycle.isQuietDial)
    }

    @Test("a failure no redial can fix ends the watch and is shown")
    func aTerminalFailureIsShown() {
        var session = watchDialling()
        session.wire(.connecting)
        let mismatch = ClientSession.Phase.failed("Update Peering on the Mac.")
        session.wire(mismatch, failure: .init(reason: .protocolMismatch))
        #expect(session.phase == mismatch)
        #expect(session.lifecycle.state == .ended(.failed(.protocolMismatch), hasBeenReady: true, attempt: 8))
        #expect(!session.timerIsRunning)
    }

    @Test("a code to confirm is shown, and from then the dial is in sight like any other")
    func aCodeToConfirmIsShown() {
        var session = watchDialling()
        session.wire(.confirming(code: "123456"))
        #expect(session.phase == .confirming(code: "123456"))
        #expect(!session.lifecycle.isQuietDial)
        #expect(session.lifecycle.isLive)
        #expect(session.lifecycle.isDialling)
    }

    @Test("a quiet dial that never answers is closed when its window passes, with nothing shown")
    func aSilentQuietDialIsClosedUnseen() {
        var session = watchDialling()
        session.wire(.connecting)
        #expect(session.send(.reconnectWindowChecked, after: 100) == [.closeDial, .scheduleRedial(after: .seconds(6))])
        #expect(session.phase == Script.dropped)
        #expect(session.lifecycle.hasGivenUpResuming)
    }

    @Test("the person opening that Mac closes the quiet dial and starts a connection of their own")
    func openingClosesTheQuietDial() {
        var session = watchDialling()
        session.wire(.connecting)
        let effects = session.send(.opened(takingOver: false))
        #expect(effects == [.closeDial, .clearCarriedState, .dial(.init(intent: .open, number: 11)), .tellActivity(.connecting)])
        #expect(session.phase == .idle)
        #expect(!session.lifecycle.isQuietDial)
        #expect(!session.lifecycle.hasBeenReady)
        #expect(session.timerAgreesWithState)
        #expect(!session.timerWasMisused)
    }

    @Test("every report of any other dial is shown", arguments: [SessionLifecycle.Event.retryPressed, .appReturned(canDialNow: true)])
    func aLoudDialShowsItsReports(event: SessionLifecycle.Event) {
        var session = Script.gaveUp()
        session.send(event, after: 300)
        #expect(session.phase == .idle)
        session.wire(.connecting)
        #expect(session.phase == .connecting)
        session.wire(Self.timedOut, failure: .init(reason: .timedOut))
        #expect(session.phase == Self.timedOut)
    }

    @Test("a session's word on the restore at launch is not written over another Mac that is still open, unless it asks for the restore")
    func theRestoreIsOneForTheWholeApp() {
        #expect(SessionResume.writesRestoreAtLaunch(true, anotherMacIsOpen: true))
        #expect(SessionResume.writesRestoreAtLaunch(true, anotherMacIsOpen: false))
        #expect(SessionResume.writesRestoreAtLaunch(false, anotherMacIsOpen: false))
        #expect(!SessionResume.writesRestoreAtLaunch(false, anotherMacIsOpen: true))
    }
}
