/// The on-screen Mac keyboard: four rows like the iPhone's, with control, option and command on the bottom row. Mac virtual keycodes, the values `CGEvent` takes.
public enum MacKeyboardLayout {
    public enum Page: Sendable { case letters, symbols }

    public enum Key: Hashable, Sendable {
        case character(base: String, shifted: String, keyCode: UInt16)
        case modifier(Modifiers, keyCode: UInt16, symbol: String)
        /// A key drawn with an SF Symbol: delete, escape, tab, the arrows.
        case named(systemImage: String, keyCode: UInt16)
        case space
        case switchPage(to: Page)
    }

    public struct Slot: Hashable, Sendable {
        public let key: Key
        /// Relative to a letter key's width.
        public let width: Double
    }

    public static let shift = Key.modifier(.shift, keyCode: 56, symbol: "⇧")
    public static let delete = Key.named(systemImage: "delete.left", keyCode: 51)

    public static func rows(for page: Page) -> [[Slot]] {
        switch page {
        case .letters: [
            letters("qwertyuiop"),
            letters("asdfghjkl"),
            [Slot(key: shift, width: 1.4)] + letters("zxcvbnm") + [Slot(key: delete, width: 1.4)],
            bottomRow(switchTo: .symbols),
        ]
        case .symbols: [
            "1234567890".map { digit in Slot(key: symbolKey(String(digit)), width: 1) },
            [named("escape", 53, width: 1.2), named("arrow.right.to.line", 48, width: 1.2)] + "-=[]\\;'".map { Slot(key: symbolKey(String($0)), width: 1) },
            [Slot(key: shift, width: 1.4)] + ",./`".map { Slot(key: symbolKey(String($0)), width: 1) } + [Slot(key: delete, width: 1.4)],
            bottomRow(switchTo: .letters),
        ]
        }
    }

    private static func bottomRow(switchTo page: Page) -> [Slot] {
        [
            Slot(key: .switchPage(to: page), width: 1.3),
            Slot(key: .modifier(.control, keyCode: 59, symbol: "⌃"), width: 1.1),
            Slot(key: .modifier(.option, keyCode: 58, symbol: "⌥"), width: 1.1),
            Slot(key: .modifier(.command, keyCode: 55, symbol: "⌘"), width: 1.3),
            Slot(key: .space, width: 3),
            named("arrow.left", 123, width: 0.9),
            named("arrow.up", 126, width: 0.9),
            named("arrow.down", 125, width: 0.9),
            named("arrow.right", 124, width: 0.9),
        ]
    }

    private static func letters(_ row: String) -> [Slot] {
        row.map { letter in
            let base = String(letter)
            return Slot(key: .character(base: base, shifted: base.uppercased(), keyCode: letterKeyCodes[base] ?? 0), width: 1)
        }
    }

    private static func named(_ systemImage: String, _ keyCode: UInt16, width: Double) -> Slot {
        Slot(key: .named(systemImage: systemImage, keyCode: keyCode), width: width)
    }

    private static func symbolKey(_ base: String) -> Key {
        let (shifted, keyCode) = symbolKeys[base] ?? (base, 0)
        return .character(base: base, shifted: shifted, keyCode: keyCode)
    }

    private static let letterKeyCodes: [String: UInt16] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13, "e": 14,
        "r": 15, "y": 16, "t": 17, "o": 31, "u": 32, "i": 34, "p": 35, "l": 37, "j": 38, "k": 40, "n": 45, "m": 46,
    ]

    /// What each key prints with shift on a US Mac layout, and its keycode.
    private static let symbolKeys: [String: (String, UInt16)] = [
        "1": ("!", 18), "2": ("@", 19), "3": ("#", 20), "4": ("$", 21), "5": ("%", 23), "6": ("^", 22), "7": ("&", 26),
        "8": ("*", 28), "9": ("(", 25), "0": (")", 29), "-": ("_", 27), "=": ("+", 24), "[": ("{", 33), "]": ("}", 30),
        "\\": ("|", 42), ";": (":", 41), "'": ("\"", 39), ",": ("<", 43), ".": (">", 47), "/": ("?", 44), "`": ("~", 50),
    ]
}
