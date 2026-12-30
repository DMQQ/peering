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

    @Test("a key with a name sends the shell's sequence for it, whatever it is held with", arguments: [
        (0x52, "\u{1B}[A"), (0x51, "\u{1B}[B"), (0x4F, "\u{1B}[C"), (0x50, "\u{1B}[D"),
        (0x4A, "\u{1B}[H"), (0x4D, "\u{1B}[F"), (0x4B, "\u{1B}[5~"), (0x4E, "\u{1B}[6~"), (0x4C, "\u{1B}[3~"),
        (0x28, "\r"), (0x29, "\u{1B}"), (0x2A, "\u{7F}"), (0x2B, "\t"),
    ])
    func namedKeys(usage: Int, sequence: String) {
        #expect(TerminalKeyInput.bytes(usage: usage, characters: "", control: false, alternate: false) == sequence)
        #expect(TerminalKeyInput.bytes(usage: usage, characters: "x", control: true, alternate: true) == sequence)
    }

    @Test("control and option letters are encoded")
    func modifiedLetters() {
        #expect(TerminalKeyInput.bytes(usage: 0x06, characters: "c", control: true, alternate: false) == "\u{03}")
        #expect(TerminalKeyInput.bytes(usage: 0x05, characters: "b", control: false, alternate: true) == "\u{1B}b")
        #expect(TerminalKeyInput.bytes(usage: 0x06, characters: "C", control: true, alternate: false) == "\u{03}")
        #expect(TerminalKeyInput.bytes(usage: 0x04, characters: "a", control: true, alternate: false) == "\u{01}")
        #expect(TerminalKeyInput.bytes(usage: 0x1D, characters: "z", control: true, alternate: false) == "\u{1A}")
    }

    @Test("a plain character goes as itself, and a bare modifier sends nothing")
    func plain() {
        #expect(TerminalKeyInput.bytes(usage: 0x04, characters: "a", control: false, alternate: false) == "a")
        #expect(TerminalKeyInput.bytes(usage: 0xE1, characters: "", control: false, alternate: false) == nil)
    }

    /// The app passes the key without its modifiers, so Control has to be applied here.
    @Test("Control with a key that is not a letter sends its control code", arguments: [
        (0x2C, " ", "\u{00}"), (0x2F, "[", "\u{1B}"), (0x31, "\\", "\u{1C}"), (0x30, "]", "\u{1D}"), (0x1E, "1", "1"),
    ])
    func controlWithPunctuation(usage: Int, characters: String, code: String) {
        #expect(TerminalKeyInput.bytes(usage: usage, characters: characters, control: true, alternate: false) == code)
    }
}
