/// The on-screen Mac keyboard: a MacBook's main block on one page, and the punctuation, function keys and arrows on a second, because all of them in one phone-wide block are too small to hit.
/// Keycodes are Mac virtual keycodes, the values `CGEvent` takes. Only the left modifiers: the protocol collapses left and right into one bit.
public enum MacKeyboardLayout {
    public enum Page: Sendable { case letters, symbols }

    public enum Key: Hashable, Sendable {
        case character(base: String, shifted: String, keyCode: UInt16)
        case modifier(Modifiers, keyCode: UInt16, symbol: String)
        /// Caps lock is kept on the phone and applied to letters, so the Mac's own caps state is never touched.
        case capsLock
        /// A key drawn with an SF Symbol: delete, return, tab, the arrows.
        case named(systemImage: String, keyCode: UInt16)
        /// A key labelled in text: esc and the function keys.
        case labelled(String, keyCode: UInt16)
        case space
    }

    public struct Slot: Hashable, Sendable {
        public let key: Key
        /// Relative to a letter key's width within its row.
        public let width: Double
    }

    public static let spaceKeyCode: UInt16 = 49

    public static func rows(for page: Page) -> [[Slot]] {
        switch page {
        case .letters: [
            symbols("`1234567890"),
            [tab] + letters("qwertyuiop"),
            [Slot(key: .capsLock, width: 1.5)] + letters("asdfghjkl"),
            [shift] + letters("zxcvbnm") + [delete],
            [labelled("esc", 53, width: 1.1), control, option, command, Slot(key: .space, width: 4.4), returnKey],
        ]
        case .symbols: [
            [labelled("esc", 53, width: 1)] + functionKeys(0..<6),
            functionKeys(6..<12) + [Slot(key: delete.key, width: 1)],
            symbols("-=[]\\;',./"),
            [tab, shift] + arrows + [returnKey],
            [control, option, command, Slot(key: .space, width: 5)],
        ]
        }
    }

    private static let tab = Slot(key: .named(systemImage: "arrow.right.to.line", keyCode: 48), width: 1.5)
    private static let delete = Slot(key: .named(systemImage: "delete.left", keyCode: 51), width: 2)
    private static let returnKey = Slot(key: .named(systemImage: "return", keyCode: 36), width: 2)
    private static let shift = Slot(key: .modifier(.shift, keyCode: 56, symbol: "⇧"), width: 2)
    private static let control = Slot(key: .modifier(.control, keyCode: 59, symbol: "⌃"), width: 1.1)
    private static let option = Slot(key: .modifier(.option, keyCode: 58, symbol: "⌥"), width: 1.1)
    private static let command = Slot(key: .modifier(.command, keyCode: 55, symbol: "⌘"), width: 1.3)

    private static let arrows = [
        Slot(key: .named(systemImage: "arrowtriangle.left.fill", keyCode: 123), width: 1),
        Slot(key: .named(systemImage: "arrowtriangle.up.fill", keyCode: 126), width: 1),
        Slot(key: .named(systemImage: "arrowtriangle.down.fill", keyCode: 125), width: 1),
        Slot(key: .named(systemImage: "arrowtriangle.right.fill", keyCode: 124), width: 1),
    ]

    private static func labelled(_ label: String, _ keyCode: UInt16, width: Double) -> Slot {
        Slot(key: .labelled(label, keyCode: keyCode), width: width)
    }

    private static func functionKeys(_ range: Range<Int>) -> [Slot] {
        range.map { index in labelled("F\(index + 1)", functionKeyCodes[index], width: 1) }
    }

    private static func letters(_ row: String) -> [Slot] {
        row.map { letter in
            let base = String(letter)
            return Slot(key: .character(base: base, shifted: base.uppercased(), keyCode: letterKeyCodes[base] ?? 0), width: 1)
        }
    }

    private static func symbols(_ row: String) -> [Slot] {
        row.map { symbol in
            let base = String(symbol)
            let (shifted, keyCode) = symbolKeys[base] ?? (base, 0)
            return Slot(key: .character(base: base, shifted: shifted, keyCode: keyCode), width: 1)
        }
    }

    private static let functionKeyCodes: [UInt16] = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]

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
