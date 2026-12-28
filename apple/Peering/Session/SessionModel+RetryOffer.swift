import PeeringKit

extension SessionModel {
    /// Whether the failure on screen offers to dial its Mac again, with ``reconnectToLastHost(takingOver:)``. The rule is ``RetryOffer``.
    var offersRetryAfterFailure: Bool {
        guard failureMessage != nil else { return false }
        return RetryOffer.isOffered(
            failedHostID: currentHostID,
            lastDialledHostID: LastMacStore().lastMac?.hostID,
            cause: failureCause
        )
    }
}
