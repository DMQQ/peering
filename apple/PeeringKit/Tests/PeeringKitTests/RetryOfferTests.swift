import PeeringKit
import RemoteCore
import Testing

struct RetryOfferTests {
    private func isOffered(_ cause: ClientSession.FailureCause?, failed: String? = "studio", last: String? = "studio") -> Bool {
        RetryOffer.isOffered(failedHostID: failed, lastDialledHostID: last, cause: cause)
    }

    @Test func aMacThatNeverSentItsScreenCanBeDialledAgain() {
        #expect(isOffered(.pictureNeverStarted))
    }

    @Test func aTimeoutOrADropCanBeDialledAgain() {
        #expect(isOffered(.connectTimedOut))
        #expect(isOffered(.relayHostOffline))
        #expect(isOffered(.network(.connectionReset)))
        #expect(isOffered(.lanAddressNotFound))
    }

    @Test func aFailureWithNoKnownCauseCanBeDialledAgain() {
        #expect(isOffered(nil))
    }

    @Test func aFailureOnlyAnUpdateOrANewPairingCuresOffersNoRetry() {
        #expect(!isOffered(.protocolMismatch(client: 20, host: 21)))
        #expect(!isOffered(.relayVersionMismatch(host: nil, client: 21)))
        #expect(!isOffered(.identityChanged(hostID: "studio")))
        #expect(!isOffered(.noPinOnFile(hostID: "studio")))
        #expect(!isOffered(.hostIDMismatch(dialled: "studio", answered: "other")))
    }

    @Test func aTypedAddressHasNoMacOnRecordToDialAgain() {
        #expect(!isOffered(.connectTimedOut, failed: nil, last: nil))
    }

    @Test func aFirstPairingByIDIsNotDialledAgainAsAPairedMac() {
        #expect(!isOffered(.relayHostOffline, failed: "typed-id", last: nil))
    }

    @Test func aRedialThatWouldGoToAnotherMacIsNotOffered() {
        #expect(!isOffered(.connectTimedOut, failed: "studio", last: "laptop"))
    }
}
