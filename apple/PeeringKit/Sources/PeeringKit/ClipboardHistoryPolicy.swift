import Foundation

/// What the phone keeps of the clipboard the Mac sends. The whole history is one file, read and written in full, so one huge copy would slow every later one.
public enum ClipboardHistoryPolicy {
    public static let maximumEntryBytes = 100_000

    public static func remembers(_ text: String) -> Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && text.utf8.count <= maximumEntryBytes
    }
}
