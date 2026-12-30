import Foundation
import RemoteCore

public struct ClipboardHistoryEntry: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let text: String
    public let at: Date

    public init(id: UUID = UUID(), text: String, at: Date) {
        self.id = id
        self.text = text
        self.at = at
    }
}

/// The text copied on the Mac that the phone keeps, newest first, each text once.
public struct ClipboardHistory: Equatable, Sendable {
    public static let limit = 25

    public private(set) var entries: [ClipboardHistoryEntry]

    public init(entries: [ClipboardHistoryEntry] = []) {
        self.entries = entries
    }

    /// A secret is not kept, and one an earlier build kept before it could tell is dropped.
    public mutating func received(_ payload: ClipboardPayload, at date: Date) {
        guard let text = payload.text else { return }
        if payload.isConcealed {
            entries.removeAll { $0.text == text }
            return
        }
        guard ClipboardHistoryPolicy.remembers(text) else { return }
        entries.removeAll { $0.text == text }
        entries.insert(ClipboardHistoryEntry(text: text, at: date), at: 0)
        entries.removeLast(max(0, entries.count - Self.limit))
    }

    /// Puts what was stored earlier behind what is already here.
    public mutating func add(older: [ClipboardHistoryEntry]) {
        let known = Set(entries.map(\.text))
        entries = Array((entries + older.filter { !known.contains($0.text) }).prefix(Self.limit))
    }

    public mutating func remove(_ id: UUID) {
        entries.removeAll { $0.id == id }
    }

    public mutating func clear() {
        entries = []
    }
}
