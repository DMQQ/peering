import AppKit

/// How a Mac app says that what it copied is not to be shown or kept. The names are a convention between apps (nspasteboard.org), not Apple's.
enum ClipboardConcealment {
    private static let marks: Set<NSPasteboard.PasteboardType> = [
        .init("org.nspasteboard.ConcealedType"),
        .init("org.nspasteboard.TransientType"),
        // 1Password's own, from before the convention.
        .init("com.agilebits.onepassword"),
    ]

    static func isMarked(_ types: [NSPasteboard.PasteboardType]) -> Bool {
        !marks.isDisjoint(with: types)
    }
}
