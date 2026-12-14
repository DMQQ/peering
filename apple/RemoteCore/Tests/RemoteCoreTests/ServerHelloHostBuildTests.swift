import Foundation
import Testing

@testable import RemoteCore

@Suite("The Mac's app version in the hello")
struct ServerHelloHostBuildTests {
    private struct HelloFromBeforeTheField: Codable {
        var serverID: String
        var hostName: String
        var protocolVersion: UInt16
        var alreadyPaired: Bool
    }

    @Test func theVersionBuildAndSystemSurviveTheWire() throws {
        let hello = ServerHello(
            serverID: "s", hostName: "Mac", protocolVersion: ProtocolInfo.version, alreadyPaired: true,
            hostAppVersion: "1.4.2", hostAppBuild: "87", hostSystemVersion: "15.2.1"
        )
        let decoded = try MessageCodec.decode(ServerHello.self, from: MessageCodec.encode(hello))
        #expect(decoded.hostAppVersion == "1.4.2")
        #expect(decoded.hostAppBuild == "87")
        #expect(decoded.hostSystemVersion == "15.2.1")
    }

    @Test func aHelloFromAMacWithoutTheFieldsDecodesWithThemAbsent() throws {
        let older = Data(#"{"serverID":"s","hostName":"Mac","protocolVersion":21,"alreadyPaired":true}"#.utf8)
        let hello = try MessageCodec.decode(ServerHello.self, from: older)
        #expect(hello.hostAppVersion == nil)
        #expect(hello.hostAppBuild == nil)
        #expect(hello.hostSystemVersion == nil)
    }

    @Test func aHelloWithTheFieldsStillDecodesInAPhoneThatDoesNotKnowThem() throws {
        let hello = ServerHello(
            serverID: "s", hostName: "Mac", protocolVersion: ProtocolInfo.version, alreadyPaired: true,
            hostAppVersion: "1.4.2", hostAppBuild: "87", hostSystemVersion: "15.2.1"
        )
        let decoded = try MessageCodec.decode(HelloFromBeforeTheField.self, from: MessageCodec.encode(hello))
        #expect(decoded.serverID == "s")
        #expect(decoded.protocolVersion == ProtocolInfo.version)
    }

    @Test func aHelloWithoutTheFieldsSendsNoKeysForThem() throws {
        let hello = ServerHello(serverID: "s", hostName: "Mac", protocolVersion: ProtocolInfo.version, alreadyPaired: true)
        let json = try #require(String(data: MessageCodec.encode(hello), encoding: .utf8))
        #expect(!json.contains("hostApp"))
        #expect(!json.contains("hostSystem"))
    }
}
