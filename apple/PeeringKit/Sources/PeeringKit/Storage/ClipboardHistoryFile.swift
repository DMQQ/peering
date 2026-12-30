import Foundation
import os

private let clipboardLog = Logger(subsystem: "pl.dmq.peering", category: "clipboard")

/// Where the clipboard history is kept: encrypted while the phone is locked, and left out of backups.
public struct ClipboardHistoryFile {
    /// Builds before this file kept the history here, in the clear and in every backup.
    static let oldKey = "Peering.clipboardHistory"

    private let directory: URL
    private let defaults: UserDefaults

    public init(directory: URL = .applicationSupportDirectory.appending(path: "ClipboardHistory"), defaults: UserDefaults = .standard) {
        self.directory = directory
        self.defaults = defaults
    }

    private var file: URL { directory.appending(path: "history.json") }

    public var hasOldHistory: Bool { defaults.object(forKey: Self.oldKey) != nil }

    /// Throws when the file is there and cannot be read, as while the phone is locked, so that nobody saves over it believing it empty.
    /// Moves an older build's history into the file; that copy goes only once the file holds it.
    public func load() throws -> [ClipboardHistoryEntry] {
        let stored = try storedEntries()
        guard hasOldHistory else { return stored }
        var history = ClipboardHistory(entries: stored)
        if let old = defaults.data(forKey: Self.oldKey) { history.add(older: decoded(old)) }
        try save(history.entries)
        defaults.removeObject(forKey: Self.oldKey)
        return history.entries
    }

    public func save(_ entries: [ClipboardHistoryEntry]) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // On the folder, not the file: an atomic write replaces the file and the mark with it.
        var folder = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        try JSONEncoder().encode(entries).write(to: file, options: [.atomic, .completeFileProtection])
    }

    private func storedEntries() throws -> [ClipboardHistoryEntry] {
        do {
            return decoded(try Data(contentsOf: file))
        } catch CocoaError.fileReadNoSuchFile {
            return []
        }
    }

    /// Damaged bytes start the history over instead of being kept aside: they may hold a password.
    private func decoded(_ data: Data) -> [ClipboardHistoryEntry] {
        do {
            return try JSONDecoder().decode([ClipboardHistoryEntry].self, from: data)
        } catch {
            clipboardLog.error("The clipboard history could not be decoded and starts over: \(data.count) bytes")
            return []
        }
    }
}
