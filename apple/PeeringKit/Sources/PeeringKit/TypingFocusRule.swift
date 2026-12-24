/// Whether the app on the phone has to be brought to the front again before a key or click: the picture shows it even when another app has taken the keyboard since.
public enum TypingFocusRule {
    public static func needsRaise(owner: Int32?, frontmost: Int32?, frontmostIsOrdinaryApp: Bool) -> Bool {
        guard let owner, let frontmost, frontmostIsOrdinaryApp else { return false }
        return owner != frontmost
    }
}
