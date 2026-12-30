import Foundation

/// Finds the question a program puts to its terminal, "what are you?" (Primary Device Attributes, `ESC [ c`), in a shell's output.
/// Trap: fish 4 holds its prompt until this is answered, ten seconds on a terminal that stays silent, which read as a dead terminal.
public struct TerminalIdentityQuery: Sendable {
    /// A VT220 with colour: what the phone's screen can draw, and nothing it cannot.
    public static let answer = Data("\u{1B}[?62;22c".utf8)

    private enum State { case text, escape, bracket, zero }
    private var state = State.text

    public init() {}

    /// How many times `data` asks. A question may be split across reads.
    public mutating func receive(_ data: Data) -> Int {
        var count = 0
        for byte in data {
            switch (state, byte) {
            case (_, 0x1B): state = .escape
            case (.escape, UInt8(ascii: "[")): state = .bracket
            case (.bracket, UInt8(ascii: "0")): state = .zero
            case (.bracket, UInt8(ascii: "c")), (.zero, UInt8(ascii: "c")):
                count += 1
                state = .text
            default: state = .text
            }
        }
        return count
    }
}
