/// The keys offered after a modifier is latched, to finish a combo such as ⇧⌘4 without the phone keyboard. Mac virtual keycodes, the values `CGEvent` takes.
public enum ComboKeys {
    public struct Key: Hashable, Sendable {
        public let label: String
        public let keyCode: UInt16
    }

    public static let letters: [Key] = [
        ("Q", 12), ("W", 13), ("E", 14), ("R", 15), ("T", 17), ("Y", 16), ("U", 32), ("I", 34), ("O", 31), ("P", 35),
        ("A", 0), ("S", 1), ("D", 2), ("F", 3), ("G", 5), ("H", 4), ("J", 38), ("K", 40), ("L", 37),
        ("Z", 6), ("X", 7), ("C", 8), ("V", 9), ("B", 11), ("N", 45), ("M", 46),
    ].map(Key.init)

    public static let digits: [Key] = [
        ("1", 18), ("2", 19), ("3", 20), ("4", 21), ("5", 23), ("6", 22), ("7", 26), ("8", 28), ("9", 25), ("0", 29),
    ].map(Key.init)

    public static let symbols: [Key] = [
        ("-", 27), ("=", 24), ("[", 33), ("]", 30), (";", 41), ("'", 39), (",", 43), (".", 47), ("/", 44), ("\\", 42), ("`", 50), ("space", 49),
    ].map(Key.init)

    public static let all: [Key] = digits + letters + symbols

    /// With a modifier latched a typed character is meant as a combo, so it goes as its key rather than as text, in either typing mode.
    public static func typesAsKeystroke(keycodeMode: Bool, anyModifierLatched: Bool) -> Bool {
        keycodeMode || anyModifierLatched
    }
}

private extension ComboKeys.Key {
    init(_ pair: (String, UInt16)) { self.init(label: pair.0, keyCode: pair.1) }
}
