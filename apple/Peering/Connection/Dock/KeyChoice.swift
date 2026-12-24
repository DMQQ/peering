import RemoteCore

/// A key a custom dock button can press.
struct KeyChoice: Identifiable, Hashable {
    let keyCode: UInt16
    let name: String
    var id: UInt16 { keyCode }

    static let all: [KeyChoice] = named + characters

    private static let named: [KeyChoice] = [
        (36, "↩"), (48, "⇥"), (49, "␣"), (51, "⌫"), (53, "esc"),
        (123, "←"), (124, "→"), (125, "↓"), (126, "↑"),
        (122, "F1"), (120, "F2"), (99, "F3"), (118, "F4"), (96, "F5"), (97, "F6"),
        (98, "F7"), (100, "F8"), (101, "F9"), (109, "F10"), (103, "F11"), (111, "F12"),
    ].map { KeyChoice(keyCode: $0.0, name: $0.1) }

    private static let characters: [KeyChoice] = "abcdefghijklmnopqrstuvwxyz0123456789-=[];',./`\\".compactMap { character in
        KeycodeMap.macOSKeycode(forCharacter: character).map { KeyChoice(keyCode: $0, name: String(character).uppercased()) }
    }

    static func chord(keyCode: UInt16, modifiers: Modifiers) -> String {
        let marks: [(Modifiers, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
        return marks.filter { modifiers.contains($0.0) }.map(\.1).joined() + (all.first { $0.keyCode == keyCode }?.name ?? "?")
    }
}
