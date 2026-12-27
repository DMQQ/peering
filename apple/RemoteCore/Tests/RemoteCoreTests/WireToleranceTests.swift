import CoreGraphics
import Foundation
import Testing

@testable import RemoteCore

/// What `MessageCodec.decodeIfKnown` made of one payload.
private struct Reading<Message> {
    let message: Message?
    let unknown: UnknownWireValue?
}

private func read<Message: Decodable>(_ type: Message.Type, _ json: String) throws -> Reading<Message> {
    try read(type, Data(json.utf8))
}

private func read<Message: Decodable>(_ type: Message.Type, _ data: Data) throws -> Reading<Message> {
    var unknown: UnknownWireValue?
    let message = try MessageCodec.decodeIfKnown(type, from: data) { unknown = $0 }
    return Reading(message: message, unknown: unknown)
}

/// `value` as its JSON object, changed by `change`, the way a newer peer's encoder would have written it.
private func encoded<Value: Encodable>(_ value: Value, changing change: (inout [String: Any]) -> Void) throws -> Data {
    let object = try JSONSerialization.jsonObject(with: MessageCodec.encode(value))
    var fields = try #require(object as? [String: Any])
    change(&fields)
    return try JSONSerialization.data(withJSONObject: fields)
}

@Suite("A message with a case this build has no name for")
struct UnknownWireCaseTests {
    private static let teleport = #"{"teleport":{"to":"mars"}}"#

    private func skipsTeleport<Message: Decodable>(_ type: Message.Type) throws -> Bool {
        let reading = try read(type, Self.teleport)
        return reading.message == nil && reading.unknown?.value == "teleport"
    }

    @Test func isSkippedAndNamedWhateverMessageEnumItBelongsTo() throws {
        #expect(try skipsTeleport(RemoteCommand.self))
        #expect(try skipsTeleport(TerminalRequest.self))
        #expect(try skipsTeleport(TerminalEvent.self))
        #expect(try skipsTeleport(AgentRequest.self))
        #expect(try skipsTeleport(AgentEvent.self))
        #expect(try skipsTeleport(PreviewProxyCommand.self))
        #expect(try skipsTeleport(PreviewProxyEvent.self))
    }

    @Test func saysWhichEnumItDidNotKnow() throws {
        let unknown = try #require(try read(RemoteCommand.self, Self.teleport).unknown)
        #expect(unknown.type.hasSuffix("RemoteCommand"))
    }

    @Test func doesNotCostTheCommandAfterIt() throws {
        #expect(try read(RemoteCommand.self, Self.teleport).message == nil)
        #expect(try read(RemoteCommand.self, #"{"lockScreen":{}}"#).message == .lockScreen)
    }

    @Test func isStillAnErrorToTheStrictDecoderTheMacsSessionUses() {
        #expect(throws: DecodingError.self) { try MessageCodec.decode(RemoteCommand.self, from: Data(Self.teleport.utf8)) }
    }

    @Test(arguments: [
        #"{"mouseDown":{}}"#,
        #"{"mouseDown":7}"#,
        #"{"mouseDown":{"button":"left"}}"#,
        "{}",
        #"{"lockScreen":{},"requestKeyframe":{}}"#,
        #"{"teleport":{},"warp":{}}"#,
        "junk",
        "[1,2]",
    ])
    func isNotWhatAMalformedPayloadOfAKnownKindIsTakenFor(payload: String) {
        #expect(throws: DecodingError.self) { try read(RemoteCommand.self, payload) }
    }

    @Test func aFieldThisBuildHasNoNameForIsIgnored() throws {
        #expect(try read(RemoteCommand.self, #"{"mouseDown":{"button":0,"pressure":0.5}}"#).message == .mouseDown(button: .left))
        #expect(try read(RemoteCommand.self, #"{"lockScreen":{"when":"now"}}"#).message == .lockScreen)
        #expect(try read(ClientStatePayload.self, #"{"background":true,"battery":0.4}"#).message == ClientStatePayload(background: true))
    }
}

@Suite("A value this build has no name for, inside a message it knows")
struct UnknownWireValueTests {
    @Test func costsTheMessageWhenTheFieldIsRequired() throws {
        let button = try read(RemoteCommand.self, #"{"mouseDown":{"button":9}}"#)
        #expect(button.message == nil)
        #expect(button.unknown?.value == "9")
        #expect(button.unknown?.type.hasSuffix("MouseButton") == true)

        let action = try read(RemoteCommand.self, #"{"performWindowAction":{"windowID":1,"action":"shade"}}"#)
        #expect(action.message == nil)
        #expect(action.unknown?.value == "shade")
    }

    @Test func costsTheMessageWhenItIsANestedChoiceWithNoSuchCase() throws {
        let source = try read(RemoteCommand.self, #"{"setCaptureSource":{"_0":{"hologram":{"_0":4}}}}"#)
        #expect(source.message == nil)
        #expect(source.unknown?.value == "hologram")
        #expect(source.unknown?.type.hasSuffix("CaptureSource") == true)

        let mosaic = #"{"setCaptureSource":{"_0":{"mosaic":{"_0":{"canvas":[640,480],"frameRate":15,"tiles":[{"rect":{"x":0,"y":0,"width":1,"height":1},"source":{"hologram":{"_0":4}}}]}}}}}"#
        #expect(try read(RemoteCommand.self, mosaic).message == nil)

        let operation = try read(TerminalRequest.self, #"{"changeFile":{"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F","operation":{"chmod":{"path":"/tmp/a"}}}}"#)
        #expect(operation.message == nil)
        #expect(operation.unknown?.value == "chmod")
    }

    @Test func readsAsNothingInAnOptionalFieldAndKeepsTheRestOfTheMessage() throws {
        let hello = ClientHello(clientID: "phone-1", clientName: "iPhone", protocolVersion: 21, wantsPairing: false, resumeSource: .display(1), takesOver: true)
        let newer = try encoded(hello) { $0["resumeSource"] = ["hologram": ["_0": 4]] }
        var expected = hello
        expected.resumeSource = nil
        #expect(try MessageCodec.decode(ClientHello.self, from: newer) == expected)

        let raise = try read(RemoteCommand.self, #"{"raiseApplication":{"bundleIdentifier":"com.example.editor","windowID":11}}"#)
        #expect(raise.message == .raiseApplication(bundleIdentifier: "com.example.editor", windowID: 11))

        let session = try encoded(WireSampleValues.agentSession) { $0["permissionMode"] = "yolo" }
        let read = try MessageCodec.decode(AgentSessionInfo.self, from: session)
        #expect(read.permissionMode == nil)
        #expect(read.title == WireSampleValues.agentSession.title)
        #expect(read.state == .working)
    }

    @Test func readsAsTheCaseThatAlreadyMeansSomethingElseWhereTheEnumHasOne() throws {
        let failure = try read(PreviewProxyEvent.self, #"{"failure":{"id":4,"reason":"quotaExceeded"}}"#)
        #expect(failure.message == .failure(id: 4, reason: .failed))

        let step = try MessageCodec.decode(AgentPlanStep.self, from: Data(#"{"text":"Edit","status":"blocked"}"#.utf8))
        #expect(step == AgentPlanStep(text: "Edit", status: .pending))
    }

    @Test func isLeftOutOfAListOfChoicesAndTheRestAreKept() throws {
        let session = try encoded(WireSampleValues.agentSession) { $0["permissionModes"] = ["manual", "yolo", "auto"] }
        #expect(try MessageCodec.decode(AgentSessionInfo.self, from: session).permissionModes == [.manual, .auto])
    }

    @Test func isNotWhatAValueOfTheWrongTypeIsTakenFor() {
        #expect(throws: DecodingError.self) { try read(RemoteCommand.self, #"{"mouseDown":{"button":"left"}}"#) }
        #expect(throws: DecodingError.self) { try read(RemoteCommand.self, #"{"performWindowAction":{"windowID":1,"action":3}}"#) }
        #expect(throws: DecodingError.self) { try read(RemoteCommand.self, #"{"setCaptureSource":{"_0":{}}}"#) }
    }
}

@Suite("A list with a part this build cannot read")
struct UnknownWireListElementTests {
    private func display(_ id: UInt32) -> CaptureSourceDescriptor {
        CaptureSourceDescriptor(kind: .display, title: "Display \(id)", source: .display(id), pixelSize: CGSize(width: 100, height: 50))
    }

    private func descriptorObject(_ descriptor: CaptureSourceDescriptor, changing change: (inout [String: Any]) -> Void) throws -> Any {
        try JSONSerialization.jsonObject(with: encoded(descriptor, changing: change))
    }

    @Test func aCatalogueKeepsEverySourceThisBuildKnows() throws {
        let catalog = CaptureCatalog(displays: [display(1), display(2)], applications: [
            CaptureSourceDescriptor(kind: .application, title: "Editor", source: .application(7), pixelSize: CGSize(width: 80, height: 60)),
        ], dockBundleIdentifiers: ["com.example.editor"])
        let hologram = try descriptorObject(display(3)) { $0["source"] = ["hologram": ["_0": 3]] }
        let newKind = try descriptorObject(display(4)) { $0["kind"] = "headset" }
        let newer = try encoded(catalog) { fields in
            fields["displays"] = [hologram] + ((fields["displays"] as? [Any]) ?? []) + [newKind]
        }

        #expect(try MessageCodec.decode(CaptureCatalog.self, from: newer) == catalog)
    }

    @Test func aCatalogueWithABrokenSourceIsStillRefused() throws {
        let untitled = try descriptorObject(display(3)) { $0["title"] = nil }
        let broken = try encoded(CaptureCatalog(displays: [display(1)])) { $0["displays"] = [untitled] }
        #expect(throws: DecodingError.self) { try MessageCodec.decode(CaptureCatalog.self, from: broken) }
    }

    @Test func anAgentSnapshotKeepsTheSessionsWhoseStateThisBuildKnows() throws {
        let known = WireSampleValues.agentSession
        let hibernating = try JSONSerialization.jsonObject(with: encoded(known) { $0["state"] = "hibernating" })
        let both = try JSONSerialization.data(withJSONObject: ["snapshot": ["_0": [
            hibernating, try JSONSerialization.jsonObject(with: MessageCodec.encode(known)),
        ]]])
        #expect(try read(AgentEvent.self, both).message == .snapshot([known]))
    }

    @Test func aSingleSessionInAStateThisBuildDoesNotKnowCostsItsMessage() throws {
        let hibernating = try JSONSerialization.jsonObject(with: encoded(WireSampleValues.agentSession) { $0["state"] = "hibernating" })
        let created = try JSONSerialization.data(withJSONObject: ["created": ["_0": hibernating]])
        let reading = try read(AgentEvent.self, created)
        #expect(reading.message == nil)
        #expect(reading.unknown?.value == "hibernating")
    }
}

@Suite("Which frames are read before the session that handles them")
struct WireVocabularyTests {
    private func frame(_ kind: MessageKind, _ json: String) -> Frame { Frame(kind: kind, payload: Data(json.utf8)) }

    @Test func aRequestWithAnUnknownCaseOrValueIsNamedForSkipping() {
        #expect(WireVocabulary.unknownValue(in: frame(.command, #"{"teleport":{}}"#))?.value == "teleport")
        #expect(WireVocabulary.unknownValue(in: frame(.command, #"{"mouseDown":{"button":9}}"#))?.value == "9")
        #expect(WireVocabulary.unknownValue(in: frame(.terminalRequest, #"{"teleport":{}}"#))?.value == "teleport")
        #expect(WireVocabulary.unknownValue(in: frame(.agentRequest, #"{"teleport":{}}"#))?.value == "teleport")
        #expect(WireVocabulary.unknownValue(in: frame(.previewRequest, #"{"teleport":{}}"#))?.value == "teleport")
        #expect(WireVocabulary.unknownValue(in: frame(.videoTransport, #"{"transport":"carrierPigeon","reason":"test"}"#))?.value == "carrierPigeon")
        #expect(WireVocabulary.unknownValue(in: frame(.activityToken, #"{"activity":"widget","environment":"sandbox"}"#))?.value == "widget")
    }

    @Test func aRequestThisBuildReadsIsHandedOn() {
        #expect(WireVocabulary.unknownValue(in: frame(.command, #"{"lockScreen":{}}"#)) == nil)
        #expect(WireVocabulary.unknownValue(in: frame(.videoTransport, #"{"transport":"control","reason":"test"}"#)) == nil)
    }

    /// Handing it on is what keeps the failure: the Mac's session decodes it again and ends as it does today.
    @Test func aMalformedRequestIsHandedOnForItsSessionToRefuse() {
        #expect(WireVocabulary.unknownValue(in: frame(.command, "junk")) == nil)
        #expect(WireVocabulary.unknownValue(in: frame(.command, #"{"mouseDown":{}}"#)) == nil)
        #expect(WireVocabulary.unknownValue(in: frame(.agentRequest, "{}")) == nil)
    }

    @Test func aRequestOverTheSizeItsSessionRefusesUnreadIsNotReadHereEither() {
        let padding = String(repeating: "x", count: ProtocolInfo.maxControlPayload)
        #expect(WireVocabulary.unknownValue(in: frame(.command, #"{"teleport":{"to":"\#(padding)"}}"#)) == nil)
    }

    @Test func whatTheMacSendsIsLeftForTheClientSessionToRead() {
        #expect(WireVocabulary.unknownValue(in: frame(.agentEvent, #"{"teleport":{}}"#)) == nil)
        #expect(WireVocabulary.unknownValue(in: frame(.terminalEvent, #"{"teleport":{}}"#)) == nil)
        #expect(WireVocabulary.unknownValue(in: frame(.clientHello, #"{"teleport":{}}"#)) == nil)
    }
}
