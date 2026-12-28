import Foundation
import Testing

@testable import RemoteCore

@Suite("The relay's error codes")
struct RelayErrorCodeTests {
    private static let wireTexts = ["quotaExceeded", "peerAddressUnknown", "version", "unauthorized"]
    private static let codes: [RelayErrorCode] = [.quotaExceeded, .peerAddressUnknown, .versionMismatch, .unauthorized]

    /// What relay/src sends today besides the four this code acts on, and two it does not send.
    private static let unnamed = [
        "relayFull", "tooManySessions", "tooManyRequests", "invalid", "protocol", "proofRequired", "proofInvalid", "proofStale",
        "deviceRefused", "referralUnknownCode", "referralOwnCode", "referralAlreadyRedeemed", "referralsBusy", "somethingNew", "",
    ]

    @Test(arguments: zip(wireTexts, codes))
    func aCodeThisBuildActsOnReadsAsItsCaseAndWritesBackTheRelaysText(wire: String, code: RelayErrorCode) {
        #expect(RelayErrorCode(rawValue: wire) == code)
        #expect(code.rawValue == wire)
        if case .unknown = RelayErrorCode(rawValue: wire) { Issue.record("\(wire) was read as unknown") }
    }

    @Test(arguments: unnamed)
    func anyOtherCodeIsUnknownAndKeepsItsText(wire: String) {
        #expect(RelayErrorCode(rawValue: wire) == .unknown(wire))
        #expect(RelayErrorCode(rawValue: wire).rawValue == wire)
    }

    @Test func aCodeIsComparedByTheRelaysTextHoweverItWasBuilt() {
        #expect(RelayErrorCode.unknown("version") == .versionMismatch)
        #expect(RelayErrorCode.unknown("relayFull") != .unknown("tooManySessions"))
        #expect(RelayErrorCode.quotaExceeded != .unauthorized)
    }

    @Test(arguments: wireTexts + unnamed)
    func theRelaysErrorMessageDecodesWithItsCodeTyped(wire: String) throws {
        let json = try JSONSerialization.data(withJSONObject: ["type": "error", "code": wire, "message": "why"])
        let decoded = try RelayMessageCodec.decode(RelayServerMessage.self, from: json)
        #expect(decoded == .error(code: RelayErrorCode(rawValue: wire), message: "why"))
    }

    @Test(arguments: [RelayErrorCode.quotaExceeded, .peerAddressUnknown, .unauthorized, .unknown("relayFull"), .unknown("somethingNew"), .unknown("")])
    func aRefusalWithAnyCodeButTheVersionOneKeepsTheRelaysWords(code: RelayErrorCode) {
        let refusal = RelaySignallingError.refused(code: code, message: "the relay is at capacity")
        #expect(FailureCause(refusal) == .relayRefused(message: "the relay is at capacity"))
        #expect(ClientSession.FailureReason(refusal) == .relay)
        #expect(refusal.errorDescription == "The relay refused the session: the relay is at capacity")
        #expect(NetworkFailureText.describe(refusal) == "The relay refused the session: the relay is at capacity")
    }

    @Test func onlyTheVersionCodeIsReadAsAVersionMismatch() {
        let message = "host speaks v3, client speaks v2"
        #expect(FailureCause(RelaySignallingError.refused(code: .versionMismatch, message: message)) == .relayVersionMismatch(host: 3, client: 2))
        #expect(FailureCause(RelaySignallingError.refused(code: .unknown("versions"), message: message)) == .relayRefused(message: message))
    }
}
