import Testing

@testable import PeeringKit

@Suite("Terminal typing")
struct TerminalTypingTests {
    @Test("a typed line is handed over on return, corrections applied")
    func lineWithBackspace() {
        var line = TypedLine()
        line.type("lss")
        line.delete()
        line.type(" -a")
        #expect(line.submit() == "ls -a")
        #expect(line.submit() == nil)
    }

    @Test("a line edited with keys the phone cannot follow is not reported")
    func abandonedLine() {
        var line = TypedLine()
        line.type("vim")
        line.abandon()
        line.type("x")
        #expect(line.submit() == nil)
        line.type("pwd")
        #expect(line.submit() == "pwd")
    }

    @Test("arrows and editing keys become the shell's sequences")
    func namedKeys() {
        #expect(TerminalKeyInput.bytes(usage: 0x52, characters: "", control: false, alternate: false) == "\u{1B}[A")
        #expect(TerminalKeyInput.bytes(usage: 0x2B, characters: "\t", control: false, alternate: false) == "\t")
        #expect(TerminalKeyInput.bytes(usage: 0x29, characters: "", control: false, alternate: false) == "\u{1B}")
        #expect(TerminalKeyInput.bytes(usage: 0x2A, characters: "", control: false, alternate: false) == "\u{7F}")
    }

    @Test("control and option letters are encoded")
    func modifiedLetters() {
        #expect(TerminalKeyInput.bytes(usage: 0x06, characters: "c", control: true, alternate: false) == "\u{03}")
        #expect(TerminalKeyInput.bytes(usage: 0x05, characters: "b", control: false, alternate: true) == "\u{1B}b")
    }

    @Test("a plain character goes as itself, and a bare modifier sends nothing")
    func plain() {
        #expect(TerminalKeyInput.bytes(usage: 0x04, characters: "a", control: false, alternate: false) == "a")
        #expect(TerminalKeyInput.bytes(usage: 0xE1, characters: "", control: false, alternate: false) == nil)
    }
}
