import Foundation
import RemoteCore

/// What a failed dial means for the session it belonged to: whether another rung can cure it, and whether it is one more end to report.
public enum SessionResume {
    public enum FailureAction: Equatable, Sendable {
        case retrySilently
        case stopAndShowFailure
    }

    /// A different Mac answered, the pairing is gone, refused or could not be kept, or another phone holds the Mac: another rung dials the same thing and fails the same way, while the user is the only one who can fix it.
    public static func isTerminal(_ reason: ClientSession.FailureReason) -> Bool {
        switch reason {
        case .pinMismatch, .hostIDMismatch, .noPinOnFile, .protocolMismatch, .anotherDevice, .pairingRefused, .pairingNotSaved: return true
        default: return false
        }
    }

    /// Whether a retry's session still counts the end as reported. Only a dial made after the ladder gave up keeps it: that dial just asks whether the Mac came back, and each failure of it gave up again and reported the end once more. A retry inside the ladder carries on the same session, whose next stretch ends afresh.
    public static func endStaysReported(afterRetryOf givenUp: Bool, wasReported: Bool) -> Bool {
        givenUp && wasReported
    }

    /// A dial that fails after the session's end was reported is a Mac that has not come back, which is the expected answer and not one more failure to count.
    public static func reportsDialFailure(endAlreadyReported: Bool) -> Bool {
        !endAlreadyReported
    }

    /// The reason is the coarse word analytics reads, so a lost picture that a redial cures and a Mac that never began its stream share one. The cause tells them apart: redialled, the second made the person sit through the whole of ``VideoConfigWatch/patience`` again, every time.
    public static func isTerminal(reason: ClientSession.FailureReason?, cause: ClientSession.FailureCause?) -> Bool {
        (reason.map(isTerminal) ?? false) || cause == .pictureNeverStarted
    }

    public static func failureAction(
        hasBeenReady: Bool, reason: ClientSession.FailureReason? = nil, cause: ClientSession.FailureCause? = nil
    ) -> FailureAction {
        if isTerminal(reason: reason, cause: cause) { return .stopAndShowFailure }
        return hasBeenReady ? .retrySilently : .stopAndShowFailure
    }
}
