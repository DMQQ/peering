import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("What a session's flags let the app do on its own")
struct SessionResumeGuardsTests {
    private static let dropped = ClientSession.Phase.failed("The Mac stopped answering.")

    @Test("a Mac that had been ready, or has a redial owed, may be dialled again")
    func aDroppedMacMayBeRedialled() {
        #expect(SessionResume.mayRedial(hasBeenReady: true, isReconnecting: false, userEndedDeliberately: false))
        #expect(SessionResume.mayRedial(hasBeenReady: false, isReconnecting: true, userEndedDeliberately: false))
    }

    @Test("a first connection that failed with nothing owed is not dialled again")
    func aFailedFirstConnectionIsLeftAlone() {
        #expect(!SessionResume.mayRedial(hasBeenReady: false, isReconnecting: false, userEndedDeliberately: false))
    }

    @Test("a Mac the person closed is not dialled again, though it had been ready", arguments: [true, false])
    func aClosedMacIsNotRedialled(isReconnecting: Bool) {
        #expect(!SessionResume.mayRedial(hasBeenReady: true, isReconnecting: isReconnecting, userEndedDeliberately: true))
    }

    @Test("a failure found after the person closed the session is not shown")
    func aFailureAfterTheEndIsDropped() {
        #expect(SessionResume.isFailureAfterPersonEnded(Self.dropped, userEndedDeliberately: true, shown: .disconnected))
    }

    @Test("the failure that follows a Mac saying it is stopping is shown: the session is marked ended, its phase has not left yet", arguments: [
        ClientSession.Phase.ready, .connecting, .handshaking, .confirming(code: "123456"),
    ])
    func theFailureAfterAStopIsShown(shown: ClientSession.Phase) {
        #expect(!SessionResume.isFailureAfterPersonEnded(Self.dropped, userEndedDeliberately: true, shown: shown))
    }

    @Test("a failure on a session the app closed to put back is shown")
    func aFailureAfterTheAppsOwnEndIsShown() {
        #expect(!SessionResume.isFailureAfterPersonEnded(Self.dropped, userEndedDeliberately: false, shown: .disconnected))
    }

    @Test("the wire's own goodbye after the person closed the session is applied, since it clears what the Mac had set")
    func theGoodbyeIsApplied() {
        #expect(!SessionResume.isFailureAfterPersonEnded(.disconnected, userEndedDeliberately: true, shown: .disconnected))
    }

    @Test("a failure no redial can fix forgets the restore for a session the app was putting back or that had been up")
    func aTerminalFailureForgetsTheRestore() {
        #expect(SessionResume.forgetsRestoreAfterTerminalFailure(hasBeenReady: true, isComingBack: true, anotherMacIsOpen: false))
        #expect(SessionResume.forgetsRestoreAfterTerminalFailure(hasBeenReady: false, isComingBack: true, anotherMacIsOpen: false))
        #expect(SessionResume.forgetsRestoreAfterTerminalFailure(hasBeenReady: true, isComingBack: false, anotherMacIsOpen: false))
    }

    @Test("a connection the person opened that fails for good leaves the restore of the Mac before it alone")
    func aTappedConnectionKeepsTheRestore() {
        #expect(!SessionResume.forgetsRestoreAfterTerminalFailure(hasBeenReady: false, isComingBack: false, anotherMacIsOpen: false))
    }

    @Test("the restore is kept while another Mac is open, whose next drop it lets the app put back", arguments: [true, false])
    func anotherOpenMacKeepsTheRestore(hasBeenReady: Bool) {
        #expect(!SessionResume.forgetsRestoreAfterTerminalFailure(hasBeenReady: hasBeenReady, isComingBack: true, anotherMacIsOpen: true))
    }

    @Test("the first give-up has no stamp to keep")
    func theFirstGiveUpStamps() {
        #expect(!SessionResume.keepsComebackStamp(secondsSinceGaveUp: nil, secondsThisRunTook: 40, window: 180))
    }

    @Test("a comeback dial that fails inside the window keeps the first stamp")
    func aComebackDialKeepsTheStamp() {
        #expect(SessionResume.keepsComebackStamp(secondsSinceGaveUp: 60, secondsThisRunTook: 10, window: 180))
    }

    @Test("a comeback dial that began inside the window and failed after it still keeps the stamp, so the watch ends")
    func aDialThatStraddlesTheWindowKeepsTheStamp() {
        #expect(SessionResume.keepsComebackStamp(secondsSinceGaveUp: 186, secondsThisRunTook: 10, window: 180))
    }

    @Test("a dial made after the window ran out opens a new one when it fails")
    func aLaterDialOpensANewWindow() {
        #expect(!SessionResume.keepsComebackStamp(secondsSinceGaveUp: 400, secondsThisRunTook: 10, window: 180))
        #expect(!SessionResume.keepsComebackStamp(secondsSinceGaveUp: 190, secondsThisRunTook: 10, window: 180))
    }
}
