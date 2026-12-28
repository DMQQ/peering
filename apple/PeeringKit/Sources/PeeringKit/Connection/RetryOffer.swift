import RemoteCore

/// Whether a failed connection offers to dial the same Mac again.
public enum RetryOffer {
    /// - Parameters:
    ///   - failedHostID: the Mac the failed attempt was for. Nil for one dialled by a typed address.
    ///   - lastDialledHostID: the Mac a redial goes to. A first pairing by ID and a typed address leave none on record.
    public static func isOffered(failedHostID: String?, lastDialledHostID: String?, cause: ClientSession.FailureCause?) -> Bool {
        guard let failedHostID, failedHostID == lastDialledHostID else { return false }
        return cause.map(canEndDifferently) ?? true
    }

    /// False where the same dial can only fail the same way: something has to be updated or paired again first, and the sentence says what.
    private static func canEndDifferently(_ cause: ClientSession.FailureCause) -> Bool {
        switch cause {
        case .protocolMismatch, .relayVersionMismatch, .identityChanged, .noPinOnFile, .hostIDMismatch: false
        default: true
        }
    }
}
