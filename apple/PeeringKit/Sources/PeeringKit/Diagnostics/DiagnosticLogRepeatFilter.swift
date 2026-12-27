import Foundation

/// Tells a log entry the archive has not written yet from one it has, across reads of a store that hands the whole log over every time.
///
/// Trap: a read of `OSLogStore` is not one moment. An entry logged while the store is being opened can come twice in that read (only NOTICE and above, the levels kept on disk), and one from another thread can be missing from it and turn up in the next read, older than entries already written. Both reproduce on macOS and in the simulator, whatever position or predicate the read asks for. The store gives an entry no identifier, and the two copies agree in every field, so an entry is known by its exact time, thread, category, level and text. Comparing at the millisecond the file prints, as this did at first, dropped a sentence really logged twice in a row.
public struct DiagnosticLogRepeatFilter: Sendable {
    public struct Entry: Hashable, Sendable {
        public let date: Date
        public let thread: UInt64
        public let category: String
        public let level: String
        public let message: String

        public init(date: Date, thread: UInt64, category: String, level: String, message: String) {
            self.date = date
            self.thread = thread
            self.category = category
            self.level = level
            self.message = message
        }
    }

    /// How far behind the newest written entry one not yet written may still surface. Measured, late entries trail by milliseconds; a slow open of the store has taken twenty seconds.
    public static let lateArrival: TimeInterval = 60

    /// Nothing at or before this is written: it is from before the archive began, or too old to be new.
    public private(set) var horizon: Date
    private var newest: Date
    /// What was written after `horizon`.
    private var written: Set<Entry> = []

    public init(after start: Date) {
        horizon = start
        newest = start
    }

    /// True once for each entry. The store's time has microsecond steps, so two identical sentences from one thread inside the same microsecond cannot be told from a copy and are written once.
    public mutating func keeps(_ entry: Entry) -> Bool {
        guard entry.date > horizon, written.insert(entry).inserted else { return false }
        newest = max(newest, entry.date)
        return true
    }

    /// Call when a read ends: forgets what is too old to be handed over as new again.
    public mutating func endRead() {
        let moved = newest.addingTimeInterval(-Self.lateArrival)
        guard moved > horizon else { return }
        horizon = moved
        written = written.filter { $0.date > moved }
    }
}
