import Foundation

/// Tells a log entry the store hands over a second time from one that is new.
///
/// Trap: one read of `OSLogStore` on an iPhone returned NOTICE and ERROR entries twice, each copy straight after the first (35 in a day's export, never an INFO one, which is not persisted). Nothing in how the reads are windowed explains it and a Mac did not reproduce it, so the copy is dropped here.
public struct DiagnosticLogRepeatFilter: Sendable {
    private struct Mark: Equatable {
        let millisecond: Double
        let category: String
        let message: String
    }

    private var lastKept: Mark?

    public init() {}

    /// False for an entry that repeats the one kept just before it: the same category and message at the same millisecond. The archive writes milliseconds, so within one the file could not tell a copy from a second entry.
    public mutating func keeps(date: Date, category: String, message: String) -> Bool {
        let mark = Mark(millisecond: (date.timeIntervalSince1970 * 1000).rounded(.down), category: category, message: message)
        guard mark != lastKept else { return false }
        lastKept = mark
        return true
    }
}
