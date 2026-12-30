/// The command being typed straight into a shell, followed for its history and tab name.
public struct TypedLine: Sendable {
    private var text = ""
    private var isLost = false

    public init() {}

    public mutating func type(_ added: String) { text += added }

    public mutating func delete() {
        if !text.isEmpty { text.removeLast() }
    }

    /// A key that moves or completes on the far end: what the line holds is no longer known.
    public mutating func abandon() { isLost = true }

    /// The finished line on Return, or nil when there is none worth keeping.
    public mutating func submit() -> String? {
        let line = isLost || text.isEmpty ? nil : text
        text = ""
        isLost = false
        return line
    }
}

/// What a hardware keyboard's key sends a shell.
public enum TerminalKeyInput {
    private static let named: [Int: String] = [
        0x28: "\r", 0x29: "\u{1B}", 0x2A: "\u{7F}", 0x2B: "\t",
        0x4A: "\u{1B}[H", 0x4B: "\u{1B}[5~", 0x4C: "\u{1B}[3~", 0x4D: "\u{1B}[F", 0x4E: "\u{1B}[6~",
        0x4F: "\u{1B}[C", 0x50: "\u{1B}[D", 0x51: "\u{1B}[B", 0x52: "\u{1B}[A",
    ]

    /// `usage` is the HID key code.
    public static func bytes(usage: Int, characters: String, control: Bool, alternate: Bool) -> String? {
        if let sequence = named[usage] { return sequence }
        guard !characters.isEmpty else { return nil }
        if control, let code = controlCode(for: characters) { return code }
        return alternate ? "\u{1B}" + characters : characters
    }

    /// Control clears the top bits of a letter or of one of `@ [ \ ] ^ _`, and Space stands in for `@`. Any other key has no control code.
    private static func controlCode(for characters: String) -> String? {
        guard let scalar = characters.uppercased().unicodeScalars.first else { return nil }
        guard scalar == " " || ("@"..."_").contains(scalar) else { return nil }
        return String(UnicodeScalar(UInt8(scalar.value) & 0x1F))
    }
}
