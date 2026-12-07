/// The on-screen Mac keyboard: a MacBook's whole main block on one page, function row and punctuation included, and the navigation keys a MacBook reaches through fn on a second.
/// Keycodes are Mac virtual keycodes, the values `CGEvent` takes. Only the left modifiers: the protocol collapses left and right into one bit.
public enum MacKeyboardLayout {
    public enum Page: Sendable { case letters, navigation }

    public enum Key: Hashable, Sendable {
        case character(base: String, shifted: String, keyCode: UInt16)
        case modifier(Modifiers, keyCode: UInt16, symbol: String)
        /// Caps lock is kept on the phone and applied to letters, so the Mac's own caps state is never touched.
        case capsLock
        /// A key drawn with an SF Symbol: delete, return, tab, the arrows.
        case named(systemImage: String, keyCode: UInt16)
        /// A key labelled in text: esc, the function keys, home and end.
        case labelled(String, keyCode: UInt16)
        case space
        /// Empty room, as beside the up arrow of a MacBook's inverted T.
        case gap
    }

    public struct Slot: Hashable, Sendable {
        public let key: Key
        /// Relative to a letter key's width within its row.
        public let width: Double
    }

    public struct Row: Hashable, Sendable {
        public let slots: [Slot]
        /// Relative to a letter row's height: the function row is shorter, as on a MacBook.
        public let height: Double
    }

    public static let spaceKeyCode: UInt16 = 49

    /// Every letters row adds up to 14.5 units, so the columns line up as on the hardware.
    public static func rows(for page: Page) -> [Row] {
        switch page {
        case .letters: [
            Row(slots: [labelled("esc", 53, width: 1.5)] + functionKeys, height: 0.72),
            Row(slots: symbols("`1234567890-=") + [delete], height: 1),
            Row(slots: [tab] + letters("qwertyuiop") + symbols("[]\\"), height: 1),
            Row(slots: [Slot(key: .capsLock, width: 1.75)] + letters("asdfghjkl") + symbols(";'") + [returnKey], height: 1),
            Row(slots: [Slot(key: shift.key, width: 2.5)] + letters("zxcvbnm") + symbols(",./") + [upArrow, gap(1)], height: 1),
            Row(slots: [control, option, command, Slot(key: .space, width: 7.5), leftArrow, downArrow, rightArrow], height: 1),
        ]
        case .navigation: [
            Row(slots: [labelled("home", 115, width: 1), labelled("end", 119, width: 1), labelled("pg up", 116, width: 1),
                        labelled("pg dn", 121, width: 1), Slot(key: .named(systemImage: "delete.right", keyCode: 117), width: 1)], height: 1),
            Row(slots: [labelled("esc", 53, width: 1), gap(1), upArrow, gap(1), Slot(key: delete.key, width: 1)], height: 1),
            Row(slots: [Slot(key: tab.key, width: 1), leftArrow, downArrow, rightArrow, Slot(key: returnKey.key, width: 1)], height: 1),
            Row(slots: [shift.key, control.key, option.key, command.key, .space].map { Slot(key: $0, width: 1) }, height: 1),
        ]
        }
    }

    private static let tab = Slot(key: .named(systemImage: "arrow.right.to.line", keyCode: 48), width: 1.5)
    private static let delete = Slot(key: .named(systemImage: "delete.left", keyCode: 51), width: 1.5)
    private static let returnKey = Slot(key: .named(systemImage: "return", keyCode: 36), width: 1.75)
    private static let shift = Slot(key: .modifier(.shift, keyCode: 56, symbol: "⇧"), width: 2)
    private static let control = Slot(key: .modifier(.control, keyCode: 59, symbol: "⌃"), width: 1.25)
    private static let option = Slot(key: .modifier(.option, keyCode: 58, symbol: "⌥"), width: 1.25)
    private static let command = Slot(key: .modifier(.command, keyCode: 55, symbol: "⌘"), width: 1.5)

    private static let leftArrow = Slot(key: .named(systemImage: "arrowtriangle.left.fill", keyCode: 123), width: 1)
    private static let upArrow = Slot(key: .named(systemImage: "arrowtriangle.up.fill", keyCode: 126), width: 1)
    private static let downArrow = Slot(key: .named(systemImage: "arrowtriangle.down.fill", keyCode: 125), width: 1)
    private static let rightArrow = Slot(key: .named(systemImage: "arrowtriangle.right.fill", keyCode: 124), width: 1)

    private static func gap(_ width: Double) -> Slot { Slot(key: .gap, width: width) }

    private static func labelled(_ label: String, _ keyCode: UInt16, width: Double) -> Slot {
        Slot(key: .labelled(label, keyCode: keyCode), width: width)
    }

    private static var functionKeys: [Slot] {
        (0..<12).map { index in labelled("F\(index + 1)", functionKeyCodes[index], width: 13.0 / 12) }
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
