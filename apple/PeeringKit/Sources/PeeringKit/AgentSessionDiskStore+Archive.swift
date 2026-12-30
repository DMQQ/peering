import Foundation
import os

private let diskStoreLog = Logger(subsystem: "pl.dmq.peering.host", category: "agent")

/// A retired chat is moved aside rather than deleted, and kept for a while in case it is wanted back.
extension AgentSessionDiskStore {
    public static let archiveLifetime: TimeInterval = 90 * 24 * 3600

    var archiveDirectory: URL {
        directory.appendingPathComponent("Archive", isDirectory: true)
    }

    /// Moves the chat's file into the archive, dated now so its lifetime there counts from retirement.
    public func archive(_ id: UUID, now: Date = Date()) throws {
        let manager = FileManager.default
        try manager.createDirectory(at: archiveDirectory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let destination = archiveDirectory.appendingPathComponent("\(id.uuidString).json")
        if manager.fileExists(atPath: destination.path) { try manager.removeItem(at: destination) }
        try manager.moveItem(at: file(for: id), to: destination)
        try manager.setAttributes([.modificationDate: now], ofItemAtPath: destination.path)
    }

    /// Deletes archived chats archived longer ago than the lifetime, and returns how many went.
    @discardableResult
    public func pruneArchive(now: Date = Date(), lifetime: TimeInterval = archiveLifetime) throws -> Int {
        let manager = FileManager.default
        guard manager.fileExists(atPath: archiveDirectory.path) else { return 0 }
        var removed = 0
        for url in try manager.contentsOfDirectory(at: archiveDirectory, includingPropertiesForKeys: [.contentModificationDateKey]) {
            let modified = try url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate ?? now
            guard now.timeIntervalSince(modified) > lifetime else { continue }
            try manager.removeItem(at: url)
            removed += 1
        }
        return removed
    }

    /// Deletes every chat of one phone, archived ones included, or of every phone. A file this build cannot read names no owner and stays, unless every phone's chats go.
    public func removeAll(ownedBy clientID: String?) {
        for store in [self, AgentSessionDiskStore(directory: archiveDirectory)] {
            guard let clientID else {
                store.removeEveryFile()
                continue
            }
            for record in store.loadAll() where record.ownerClientID == clientID { store.remove(record.id) }
        }
    }

    private func removeEveryFile() {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        for name in names where name.hasSuffix(".json") {
            do { try FileManager.default.removeItem(at: directory.appendingPathComponent(name)) } catch {
                diskStoreLog.error("a chat could not be deleted: \(String(describing: error), privacy: .public)")
            }
        }
    }

    public func archivedIDs() -> [UUID] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: archiveDirectory.path)) ?? []
        return names.compactMap { UUID(uuidString: ($0 as NSString).deletingPathExtension) }
    }
}
