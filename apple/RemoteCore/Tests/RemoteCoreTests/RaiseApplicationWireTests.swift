import Foundation
import Testing

@testable import RemoteCore

@Suite("Bringing an app up without casting it")
struct RaiseApplicationWireTests {
    @Test("the app and the window both survive the wire", arguments: [UInt32?.none, 42])
    func roundTrip(windowID: UInt32?) throws {
        let command = RemoteCommand.raiseApplication(bundleIdentifier: "com.apple.Safari", windowID: windowID)
        let decoded = try JSONDecoder().decode(RemoteCommand.self, from: JSONEncoder().encode(command))
        #expect(decoded == command)
    }

    @Test("a host that never says it can is read as one that cannot")
    func olderHost() throws {
        let hello = ServerHello(serverID: "s", hostName: "Mac", protocolVersion: ProtocolInfo.version, alreadyPaired: true)
        let decoded = try JSONDecoder().decode(ServerHello.self, from: JSONEncoder().encode(hello))
        #expect(decoded.raisesApplications == nil)
    }

    @Test("it survives a full send queue, and a macro does not keep it")
    func policy() {
        let command = RemoteCommand.raiseApplication(bundleIdentifier: "com.apple.Safari", windowID: nil)
        #expect(command.isCritical)
        #expect(command.coalescing == .none)
        #expect(!MacroLimits.accepts(command))
    }
}
