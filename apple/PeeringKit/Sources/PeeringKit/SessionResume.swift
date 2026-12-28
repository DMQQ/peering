import Foundation
import RemoteCore

/// No single flag answers it: a drop that just landed looks identical to one whose ladder has run out, hence five facts.
public enum SessionResume {
    public enum FailureAction: Equatable, Sendable {
        case retrySilently
        case stopAndShowFailure
    }

    /// A different Mac answered, the pairing is gone, or another phone holds the Mac: another rung dials the same thing and fails the same way, while the user is the only one who can fix it.
    public static func isTerminal(_ reason: ClientSession.FailureReason) -> Bool {
        switch reason {
        case .pinMismatch, .hostIDMismatch, .noPinOnFile, .protocolMismatch, .anotherDevice: return true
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

    /// `hasBeenReady` is carried across the dial the ladder makes, else the new object looks like a first open. The phase covers what the flags cannot: they outlive the moment they described, so a consumed `userEndedDeliberately` after Disconnect leaves a ready session that is not being put back.
    public static func isUnderWay(
        hasBeenReady: Bool,
        userEndedDeliberately: Bool,
        hasGivenUpResuming: Bool,
        isReconnecting: Bool,
        phase: ClientSession.Phase
    ) -> Bool {
        guard hasBeenReady, !userEndedDeliberately, !hasGivenUpResuming else { return false }

        switch phase {
        case .idle, .connecting, .handshaking, .confirming, .ready:
            // `.idle` is only the swap window between the ladder building a new session and its first `.connecting`; letting go there would flicker the picker. A user-started dial cannot be here, because a new target does not inherit `hasBeenReady`.
            return true
        case .failed, .disconnected:
            // A failure with nothing armed is not being put back: after the ladder runs out or the
            // user ends the session the phase never changes again, so a kept frame would stay.
            return isReconnecting
        }
    }
}
