import AppKit
import RemoteCore
import Testing

@testable import HostSources

@MainActor
struct ClipboardPasteboardTests {
    /// A pasteboard of its own, so the test neither reads nor replaces what the person has copied.
    private func read(_ text: String, marked marks: [String]) -> ClipboardPayload? {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.clearContents()
        board.setString(text, forType: .string)
        for mark in marks { board.setData(Data(), forType: .init(mark)) }
        return ClipboardPasteboard.read(from: board)
    }

    @Test(arguments: ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType", "com.agilebits.onepassword"])
    func textMarkedSecretIsSentWithTheMark(mark: String) throws {
        let payload = try #require(read("hunter2", marked: [mark]))
        #expect(payload.isConcealed)
        #expect(payload.text == "hunter2")
    }

    @Test func ordinaryTextIsNot() throws {
        let payload = try #require(read("hello", marked: ["com.example.note"]))
        #expect(!payload.isConcealed)
        #expect(payload.text == "hello")
    }
}
