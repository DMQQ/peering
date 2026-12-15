/// Which button of the Mac's Touch ID dialog opens its password field. The labels are in the Mac's language, so the button is chosen by its role or its place, never by its words.
public enum TouchIDFallbackButton {
    /// - Parameters:
    ///   - buttonCount: how many buttons the dialog lists.
    ///   - cancelIndex: the one the window names as its Cancel button. macOS 26 names none, and lists "Use Password…" first, above Cancel.
    /// - Returns: nil when Cancel is the only button, as in a dialog that offers no password.
    public static func index(buttonCount: Int, cancelIndex: Int?) -> Int? {
        guard buttonCount >= 2 else { return nil }
        guard let cancelIndex else { return 0 }
        return (0..<buttonCount).first { $0 != cancelIndex }
    }
}
