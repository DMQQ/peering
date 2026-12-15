import Foundation

/// What the share extension left in the App Group for the app to send to a Mac. One folder per share, named by the extension; see `ShareViewController`.
nonisolated enum SharedInbox {
    private static let folderName = "ShareInbox"
    /// A share that was never sent is not kept for ever: the files are copies the person has lost track of.
    private static let lifetime: TimeInterval = 24 * 60 * 60

    private static var root: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedStore.suiteName)?
            .appendingPathComponent(folderName, isDirectory: true)
    }

    /// Every staged file, oldest share first. Expired shares are removed on the way.
    static func pending() -> [URL] {
        guard let root else { return [] }
        let manager = FileManager.default
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        // Best effort: an unreadable inbox is an empty one, and the next share writes a fresh folder.
        let batches = (try? manager.contentsOfDirectory(at: root, includingPropertiesForKeys: keys)) ?? []
        var files: [URL] = []
        for batch in batches.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            let modified = (try? batch.resourceValues(forKeys: Set(keys)).contentModificationDate) ?? .distantPast
            if Date.now.timeIntervalSince(modified) > lifetime {
                try? manager.removeItem(at: batch)
                continue
            }
            files += (try? manager.contentsOfDirectory(at: batch, includingPropertiesForKeys: nil)) ?? []
        }
        return files
    }

    /// Removes the shares those files came from, once their upload has ended.
    static func discard(_ files: [URL]) {
        let batches = Set(files.map { $0.deletingLastPathComponent() })
        for batch in batches where batch.deletingLastPathComponent().lastPathComponent == folderName {
            try? FileManager.default.removeItem(at: batch)
        }
    }
}
