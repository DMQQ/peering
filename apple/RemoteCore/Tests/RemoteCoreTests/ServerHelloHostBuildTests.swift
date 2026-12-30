import Foundation
import Testing

@testable import RemoteCore

@Suite("The Mac's app version in the hello")
struct ServerHelloHostBuildTests {
    @Test func aHelloFromAMacWithoutTheFieldsDecodesWithThemAbsent() throws {
        let older = Data(#"{"serverID":"s","hostName":"Mac","protocolVersion":21,"alreadyPaired":true}"#.utf8)
        let hello = try MessageCodec.decode(ServerHello.self, from: older)
        #expect(hello.hostAppVersion == nil)
        #expect(hello.hostAppBuild == nil)
        #expect(hello.hostSystemVersion == nil)
    }

    @Test func aHelloWithoutTheFieldsSendsNoKeysForThem() throws {
        let hello = ServerHello(serverID: "s", hostName: "Mac", protocolVersion: ProtocolInfo.version, alreadyPaired: true)
        let json = try #require(String(data: MessageCodec.encode(hello), encoding: .utf8))
        #expect(!json.contains("hostApp"))
        #expect(!json.contains("hostSystem"))
    }
}
