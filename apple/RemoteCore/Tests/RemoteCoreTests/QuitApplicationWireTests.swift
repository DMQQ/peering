import Foundation
import Testing

@testable import RemoteCore

@Suite("Force-quitting an app from the phone, on the wire")
struct QuitApplicationWireTests {
    @Test("the command travels as its documented JSON and decodes back")
    func roundTrip() throws {
        let command = RemoteCommand.quitApplication(bundleIdentifier: "com.apple.Safari")
        let data = try JSONEncoder().encode(command)
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: [String: String]])
        #expect(object == ["quitApplication": ["bundleIdentifier": "com.apple.Safari"]])
        #expect(try JSONDecoder().decode(RemoteCommand.self, from: data) == command)
    }

    @Test("a Mac whose hello does not mention it is never sent it")
    func olderMacSaysNothing() throws {
        let hello = #"{"serverID":"a","hostName":"b","protocolVersion":1,"alreadyPaired":true}"#
        let decoded = try JSONDecoder().decode(ServerHello.self, from: Data(hello.utf8))
        #expect(decoded.quitsApplications == nil)
    }

    @Test("it is not something a macro may replay")
    func notInMacros() {
        #expect(!MacroLimits.accepts(.quitApplication(bundleIdentifier: "com.apple.Safari")))
    }
}
