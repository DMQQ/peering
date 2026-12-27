import Testing
@testable import PeeringKit

struct ConnectionEndingTests {
    private func cause(
        saidGoodbye: Bool = false, closedByHost: Bool = false, endedForSilence: Bool = false, failedHere: Bool = false, transportError: String? = nil
    ) -> String {
        ConnectionEnding(
            saidGoodbye: saidGoodbye, closedByHost: closedByHost, endedForSilence: endedForSilence, failedHere: failedHere, transportError: transportError
        ).cause
    }

    @Test func aGoodbyeIsThePhonesOwnEnding() {
        #expect(cause(saidGoodbye: true) == "the phone said goodbye")
    }

    @Test("closing the connection after a goodbye reports a cancel, which is not a second cause")
    func aGoodbyeOutranksTheErrorItsOwnCloseReports() {
        #expect(cause(saidGoodbye: true, transportError: "Operation canceled") == "the phone said goodbye")
    }

    @Test func silenceIsNamedEvenThoughTheMacDidTheClosing() {
        #expect(cause(closedByHost: true, endedForSilence: true) == "this Mac ended it, the phone had stopped answering")
    }

    @Test func aFailureFoundHereIsTheMacsEnding() {
        #expect(cause(failedHere: true, transportError: "Operation canceled") == "this Mac ended it after the failure logged above")
    }

    @Test func aCloseAskedForHereIsTheMacsEnding() {
        #expect(cause(closedByHost: true) == "this Mac closed it")
    }

    @Test func anErrorWithNothingAskedForIsTheTransports() {
        #expect(cause(transportError: "Connection reset by peer") == "the transport failed: Connection reset by peer")
    }

    @Test func aCloseWithNoGoodbyeAndNoErrorIsThePhonesWithoutAWord() {
        #expect(cause() == "the phone closed it without a goodbye")
    }
}
