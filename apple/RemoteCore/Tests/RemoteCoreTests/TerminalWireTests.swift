import Foundation
import Testing

@testable import RemoteCore

@Suite("Terminal wire protocol")
struct TerminalWireTests {
    @Test("terminal frames have distinct stable message kinds")
    func messageKinds() {
        #expect(MessageKind.terminalRequest.rawValue == 0x15)
        #expect(MessageKind.terminalEvent.rawValue == 0x16)
        #expect(MessageKind.allCases.contains(.terminalRequest))
        #expect(MessageKind.allCases.contains(.terminalEvent))
    }

    @Test("terminal text removes ANSI and applies carriage return and backspace")
    func sanitizesTerminalText() {
        let bytes = Data("\u{1B}[32mgreen\u{1B}[0m\rblue\nabc\u{08}d\u{1B}]0;title\u{07}".utf8)
        #expect(TerminalTextSanitizer.render(bytes) == "blue\nabd")
    }
}
