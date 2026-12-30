import RemoteCore
import Testing
@testable import PeeringKit

@Suite struct SessionResumeTerminalTests {
    /// No `default`: a new reason does not build until somebody decides whether a redial can cure it.
    private func onlyThePersonCanFix(_ reason: ClientSession.FailureReason) -> Bool {
        switch reason {
        case .pinMismatch, .hostIDMismatch, .noPinOnFile, .protocolMismatch, .anotherDevice, .pairingRefused, .pairingNotSaved:
            true
        case .busy, .identity, .handshake, .pinsUnreadable, .timedOut, .hostClosed, .refused,
             .transport, .relay, .hostReportedError, .unresponsive, .unresponsiveAfterCheck, .videoLost, .other:
            false
        }
    }

    @Test("a Mac that was ready is redialled unless only the person can fix what failed", arguments: ClientSession.FailureReason.allCases)
    func whichFailuresStopTheLadder(reason: ClientSession.FailureReason) {
        #expect(SessionResume.isTerminal(reason) == onlyThePersonCanFix(reason))
        #expect(SessionResume.failureAction(hasBeenReady: true, reason: reason) == (onlyThePersonCanFix(reason) ? .stopAndShowFailure : .retrySilently))
    }

    @Test("a first connection that fails is shown, whatever the reason", arguments: ClientSession.FailureReason.allCases)
    func aFirstConnectionIsNeverRetried(reason: ClientSession.FailureReason) {
        #expect(SessionResume.failureAction(hasBeenReady: false, reason: reason) == .stopAndShowFailure)
    }

    @Test func aMacThatNeverBeganItsStreamStopsTheLadderThoughALostPictureRetries() {
        #expect(SessionResume.failureAction(hasBeenReady: true, reason: .videoLost, cause: .pictureNeverStarted) == .stopAndShowFailure)
    }

    @Test(arguments: [ClientSession.FailureCause.videoLost, .hostUnresponsive, .hostClosed, .connectTimedOut])
    func aLostPictureWithAnyOtherCauseStillRetries(cause: ClientSession.FailureCause) {
        #expect(SessionResume.failureAction(hasBeenReady: true, reason: .videoLost, cause: cause) == .retrySilently)
    }

    @Test func noReasonFallsBackToWhetherTheMacWasReady() {
        #expect(SessionResume.failureAction(hasBeenReady: true, reason: nil) == .retrySilently)
        #expect(SessionResume.failureAction(hasBeenReady: false, reason: nil) == .stopAndShowFailure)
    }
}
