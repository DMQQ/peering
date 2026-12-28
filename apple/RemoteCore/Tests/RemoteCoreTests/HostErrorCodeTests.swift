import Foundation
import Testing

@testable import RemoteCore

@Suite("The Mac's error codes")
struct HostErrorCodeTests {
    private static let wireTexts = ["hostStopped", "anotherDevice"]
    private static let codes: [HostErrorCode] = [.hostStopped, .anotherDevice]

    @Test(arguments: zip(wireTexts, codes))
    func aCodeThisBuildActsOnReadsAsItsCaseAndWritesBackTheMacsText(wire: String, code: HostErrorCode) {
        #expect(HostErrorCode(rawValue: wire) == code)
        #expect(code.rawValue == wire)
        if case .unknown = HostErrorCode(rawValue: wire) { Issue.record("\(wire) was read as unknown") }
    }

    /// `session` is what the Mac sends with every other failure.
    @Test(arguments: ["session", "other", "somethingNew", "HostStopped", ""])
    func anyOtherCodeIsUnknownAndKeepsItsText(wire: String) {
        #expect(HostErrorCode(rawValue: wire) == .unknown(wire))
        #expect(HostErrorCode(rawValue: wire).rawValue == wire)
    }

    @Test func aCodeIsComparedByTheMacsTextHoweverItWasBuilt() {
        #expect(HostErrorCode.unknown("hostStopped") == .hostStopped)
        #expect(HostErrorCode.hostStopped != .anotherDevice)
    }

    @Test func theTextAMacPutsOnTheWireForEachCodeIsTheOneShippedBuildsRead() {
        #expect(ErrorPayload.hostStoppedCode == "hostStopped")
        #expect(ErrorPayload.anotherDeviceCode == "anotherDevice")
    }

    @Test(arguments: wireTexts + ["session", "somethingNew"])
    func anErrorFrameIsReadWithItsCodeTypedAndSentUnchanged(wire: String) throws {
        let json = try JSONSerialization.data(withJSONObject: ["code": wire, "message": "why"])
        let payload = try MessageCodec.decode(ErrorPayload.self, from: json)
        #expect(payload.hostCode == HostErrorCode(rawValue: wire))
        #expect(payload.code == wire)
        #expect(try MessageCodec.decode(ErrorPayload.self, from: MessageCodec.encode(payload)) == payload)
    }
}
