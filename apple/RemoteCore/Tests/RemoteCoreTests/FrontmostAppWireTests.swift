import Foundation
import RemoteCore
import Testing

struct FrontmostAppWireTests {
    @Test func frontmostAppRoundTrips() throws {
        let app = FrontmostApp(name: "Safari", bundleIdentifier: "com.apple.Safari", windowTitle: "Start Page")
        let decoded = try MessageCodec.decode(FrontmostApp.self, from: MessageCodec.encode(app))
        #expect(decoded == app)
    }

    @Test func frontmostAppWithoutATitleDecodes() throws {
        let decoded = try MessageCodec.decode(FrontmostApp.self, from: Data(#"{"name":"Finder"}"#.utf8))
        #expect(decoded == FrontmostApp(name: "Finder", bundleIdentifier: nil))
    }

    @Test func helloFromAnOlderClientReadsAsNotSupportingFrontmostApp() throws {
        let json = #"{"clientID":"a","clientName":"Phone","protocolVersion":1,"wantsPairing":false}"#
        let hello = try MessageCodec.decode(ClientHello.self, from: Data(json.utf8))
        #expect(hello.supportsFrontmostApp == nil)
    }

    @Test func helloCarriesFrontmostAppSupport() throws {
        let hello = ClientHello(clientID: "a", clientName: "Phone", protocolVersion: 1, wantsPairing: false, supportsFrontmostApp: true)
        let decoded = try MessageCodec.decode(ClientHello.self, from: MessageCodec.encode(hello))
        #expect(decoded.supportsFrontmostApp == true)
    }

    @Test func frontmostAppTravelsOnTheInteractiveStream() {
        #expect(StreamRouting.stream(for: Frame(kind: .frontmostApp, payload: Data("{}".utf8))) == .interactive)
    }

    @Test func frontmostAppKindByteIsStable() {
        #expect(MessageKind.frontmostApp.rawValue == 0x2A)
    }
}
