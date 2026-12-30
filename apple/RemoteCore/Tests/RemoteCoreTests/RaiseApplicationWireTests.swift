import Foundation
import Testing

@testable import RemoteCore

@Suite("Bringing an app up without casting it")
struct RaiseApplicationWireTests {
    @Test("it survives a full send queue, and a macro does not keep it")
    func policy() {
        let command = RemoteCommand.raiseApplication(bundleIdentifier: "com.apple.Safari", windowID: nil)
        #expect(command.isCritical)
        #expect(command.coalescing == .none)
        #expect(!MacroLimits.accepts(command))
    }
}
