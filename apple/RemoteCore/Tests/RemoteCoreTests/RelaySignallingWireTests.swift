import Foundation
import Testing

@testable import RemoteCore

@Suite("Relay wire pieces the other suites do not reach")
struct RelaySignallingWireTests {
    private func encoded<T: Encodable>(_ value: T) throws -> String {
        String(decoding: try RelayMessageCodec.encode(value), as: UTF8.self)
    }

    @Test func everyJSONShapeRoundTrips() throws {
        let value = RelayJSON.object([
            "null": .null, "flag": .bool(true), "n": .number(2.5), "s": .string("x"),
            "list": .array([.number(1), .string("y"), .null]), "nested": .object(["k": .bool(false)]),
        ])

        let back = try RelayMessageCodec.decode(RelayJSON.self, from: RelayMessageCodec.encode(value))

        #expect(back == value)
    }

    @Test func jsonEncodesToPlainJSON() throws {
        #expect(try encoded(RelayJSON.object(["a": .array([.bool(true), .null, .string("s"), .number(3)])]))
            == #"{"a":[true,null,"s",3]}"#)
    }

    @Test func aTopLevelNumberDecodesAsANumberNotABool() throws {
        #expect(try RelayMessageCodec.decode(RelayJSON.self, from: Data("1".utf8)) == .number(1))
    }

    @Test func refusalReasonsRoundTripIncludingOnesTheRelayAddsLater() throws {
        let reasons: [RelayActivityRefusal] = [.invalidPayload, .invalidToken, .rejected, .unavailable, .other("brandNew")]
        for reason in reasons {
            let data = try RelayMessageCodec.encode([reason])
            #expect(try RelayMessageCodec.decode([RelayActivityRefusal].self, from: data) == [reason])
        }
        #expect(try encoded([RelayActivityRefusal.invalidPayload, .other("brandNew")]) == #"["invalidPayload","brandNew"]"#)
    }

    @Test func activityRefusedDecodesWithAndWithoutARequestID() throws {
        let tied = try RelayMessageCodec.decode(
            RelayServerMessage.self, from: Data(#"{"type":"activityRefused","reason":"invalidToken","requestId":"r1"}"#.utf8)
        )
        let bare = try RelayMessageCodec.decode(
            RelayServerMessage.self, from: Data(#"{"type":"activityRefused","reason":"zzz"}"#.utf8)
        )
        #expect(tied == .activityRefused(.invalidToken, requestId: "r1"))
        #expect(bare == .activityRefused(.other("zzz")))
    }

    @Test func aPushQuestionFitsTheRelayOnlyWithinBothByteLimits() {
        #expect(RelayPushQuestion(question: "q", answers: ["a", "b"]).fitsTheRelay)
        #expect(RelayPushQuestion(question: String(repeating: "q", count: 512), answers: []).fitsTheRelay)
        #expect(!RelayPushQuestion(question: String(repeating: "q", count: 513), answers: []).fitsTheRelay)
        #expect(RelayPushQuestion(question: "q", answers: [String(repeating: "a", count: 160)]).fitsTheRelay)
        #expect(!RelayPushQuestion(question: "q", answers: ["ok", String(repeating: "a", count: 161)]).fitsTheRelay)
        #expect(!RelayPushQuestion(question: "q", answers: [String(repeating: "\u{00E9}", count: 81)]).fitsTheRelay)
    }

    @Test func aPushQuestionIsSentAsQAndA() throws {
        #expect(try encoded(RelayPushQuestion(question: "Go?", answers: ["y"])) == #"{"a":["y"],"q":"Go?"}"#)
    }

    @Test func notifyDeviceWithoutAnActionSendsOnlyTheTokenTitleAndBody() throws {
        let message = RelayClientMessage.notifyDevice(token: "tok", title: "T", body: "B")
        #expect(try encoded(message) == #"{"body":"B","deviceToken":"tok","title":"T","type":"notifyDevice"}"#)
    }

    @Test func notifyDeviceWithAnActionSendsCategoryIdsAnswersAndQuestions() throws {
        let action = RelayPushAction(
            category: "ask", sessionID: "s", approvalID: "a", answers: ["yes"],
            questions: [RelayPushQuestion(question: "Q", answers: ["1"])]
        )
        let message = RelayClientMessage.notifyDevice(token: "tok", title: "T", body: "B", source: "w1", action: action)
        #expect(try encoded(message)
            == #"{"approvalId":"a","body":"B","category":"ask","deviceToken":"tok","options":["yes"],"questions":[{"a":["1"],"q":"Q"}],"sessionId":"s","source":"w1","title":"T","type":"notifyDevice"}"#)
    }

    @Test func pingAndPresenceAndPeerRequestsHaveTheirExactShape() throws {
        #expect(try encoded(RelayClientMessage.ping) == #"{"type":"ping"}"#)
        #expect(try encoded(RelayClientMessage.hostPresence(hostID: "h")) == #"{"hostId":"h","type":"hostPresence"}"#)
        #expect(try encoded(RelayClientMessage.requestPeerAddress(videoToken: Data([0, 1, 255])))
            == #"{"type":"requestPeerAddress","videoToken":"0001ff"}"#)
    }

    @Test func referralRequestsHaveTheirExactShape() throws {
        let proof = RelayDeviceProof(publicKey: "04aa", signature: "3045", proofTime: 7)
        #expect(try encoded(RelayClientMessage.referralStatus(clientID: "c", proof: proof))
            == #"{"clientId":"c","proof":"3045","proofTime":7,"publicKey":"04aa","type":"referralStatus"}"#)
        #expect(try encoded(RelayClientMessage.redeemReferral(clientID: "c", code: "CODE", proof: proof))
            == #"{"clientId":"c","code":"CODE","proof":"3045","proofTime":7,"publicKey":"04aa","type":"redeemReferral"}"#)
    }

    @Test func registerHostWithNoticesAndProofHasItsExactShape() throws {
        let proof = RelayDeviceProof(publicKey: "04aa", signature: "3045", proofTime: 7)
        let message = RelayClientMessage.registerHost(
            deviceID: "d", name: "Mac", protocolVersion: 3, proof: proof, sessionNotices: true
        )
        #expect(try encoded(message)
            == #"{"deviceId":"d","name":"Mac","proof":"3045","proofTime":7,"protocolVersion":3,"publicKey":"04aa","sessionNotices":true,"type":"registerHost"}"#)
    }

    @Test func aSessionTokenWithAPlusSignIsRejectedNotDecodedAsBytes() throws {
        let plus = String(repeating: "+1", count: 16)
        let text = #"{"type":"sessionReady","controlHost":"h","controlPort":1,"videoHost":"h","videoPort":2,"controlToken":"\#(plus)","videoToken":"\#(plus)"}"#
        #expect(throws: RelayProtocolError.invalidToken) {
            try RelayMessageCodec.decode(RelayServerMessage.self, from: Data(text.utf8))
        }
    }
}
