import Foundation

/// The files phones are sending to this Mac, between the request that opens each and the piece that closes it: how much of each has arrived, when it last moved, and how many accepted bytes are not on disk yet.
///
/// Pure. The caller holds its own lock around each call and does the disk work outside it.
public struct UploadLedger<Key: Hashable & Sendable, Transfer: Sendable>: Sendable {
    public enum Opening: Sendable {
        /// Recorded. `replaced` is the transfer this one took the key from, which the caller discards.
        case opened(replaced: Transfer?)
        /// Too many are in progress and this key is not one of them.
        case busy
    }

    public enum Refusal: Sendable, Equatable {
        case notOpen
        /// More than the size declared at opening, which is the only end marker there is.
        case overshoot
        /// Bytes are arriving faster than the disk takes them.
        case diskBehind
        /// The last piece came before the declared size did.
        case short
    }

    public enum Piece: Sendable {
        case more(Transfer)
        case last(Transfer)
        /// The transfer is no longer held. The one given back is the caller's to discard.
        case refused(Refusal, abandoned: Transfer?)
    }

    private struct Entry: Sendable {
        let transfer: Transfer
        let expected: Int
        var received = 0
        var lastActivity: TimeInterval
    }

    private let maximumTransfers: Int
    private let idleLimit: TimeInterval
    private var entries: [Key: Entry] = [:]
    private var queued: QueuedByteBudget
    /// Whether the caller's idle sweep is running. It exists only while a transfer does.
    private var sweeping = false

    public init(
        maximumTransfers: Int = UploadWritePolicy.maximumConcurrentTransfers,
        maximumQueuedBytes: Int = UploadWritePolicy.maximumQueuedBytes,
        idleLimit: TimeInterval = UploadWritePolicy.idleSeconds
    ) {
        self.maximumTransfers = maximumTransfers
        self.idleLimit = idleLimit
        queued = QueuedByteBudget(limit: maximumQueuedBytes)
    }

    public var isEmpty: Bool { entries.isEmpty }
    public var queuedBytes: Int { queued.queued }

    /// A key already open is opened again from nothing: the phone started that file over.
    public mutating func open(_ key: Key, transfer: Transfer, expected: Int, now: TimeInterval) -> Opening {
        if entries[key] == nil, entries.count >= maximumTransfers { return .busy }
        let previous = entries.updateValue(Entry(transfer: transfer, expected: expected, lastActivity: now), forKey: key)
        return .opened(replaced: previous?.transfer)
    }

    /// Counts a piece in. Its bytes stay reserved until ``written(_:)`` says they reached the disk.
    public mutating func accept(_ bytes: Int, isLast: Bool, for key: Key, now: TimeInterval) -> Piece {
        guard var entry = entries[key] else { return .refused(.notOpen, abandoned: nil) }
        guard entry.received + bytes <= entry.expected else {
            entries[key] = nil
            return .refused(.overshoot, abandoned: entry.transfer)
        }
        guard queued.reserve(bytes) else {
            entries[key] = nil
            return .refused(.diskBehind, abandoned: entry.transfer)
        }
        entry.received += bytes
        entry.lastActivity = now
        guard isLast else {
            entries[key] = entry
            return .more(entry.transfer)
        }
        entries[key] = nil
        guard entry.received == entry.expected else {
            queued.release(bytes)
            return .refused(.short, abandoned: entry.transfer)
        }
        return .last(entry.transfer)
    }

    public mutating func written(_ bytes: Int) {
        queued.release(bytes)
    }

    /// True for the one caller that then starts the idle sweep. Every later caller is told no until a sweep has ended.
    public mutating func sweepShouldStart() -> Bool {
        guard !sweeping else { return false }
        sweeping = true
        return true
    }

    /// True when the running sweep has nothing left to watch, for the caller that then stops it.
    public mutating func sweepShouldEnd() -> Bool {
        guard sweeping, entries.isEmpty else { return false }
        sweeping = false
        return true
    }

    public mutating func abandon(_ key: Key) -> Transfer? {
        entries.removeValue(forKey: key)?.transfer
    }

    public mutating func abandonAll(where matches: (Key, Transfer) -> Bool) -> [Transfer] {
        let gone = entries.filter { matches($0.key, $0.value.transfer) }
        for key in gone.keys { entries[key] = nil }
        return gone.values.map(\.transfer)
    }

    /// The transfers that have sent nothing for the idle limit, no longer held.
    public mutating func dropIdle(now: TimeInterval) -> [(key: Key, transfer: Transfer)] {
        let idle = UploadWritePolicy.idle(entries.mapValues(\.lastActivity), now: now, limit: idleLimit)
        return idle.compactMap { key in entries.removeValue(forKey: key).map { (key, $0.transfer) } }
    }
}
