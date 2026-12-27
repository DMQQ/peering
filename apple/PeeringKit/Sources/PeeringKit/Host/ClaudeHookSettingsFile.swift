import Foundation

/// Claude Code's `settings.json` on disk: read, edited in place by ``ClaudeHookSettingsEdit``, and written back only when the edit changed something.
public struct ClaudeHookSettingsFile: Sendable {
    public enum Failure: Error, Equatable {
        /// The file is there and could not be read. It is not treated as empty, or the write would replace it.
        case unreadable(String)
    }

    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    /// Through a symlink, so a settings file kept in a dotfiles folder stays a link.
    private var target: URL { url.resolvingSymlinksInPath() }

    /// What the last write replaced. A safety copy only: nothing here ever reads it back, since the file may have changed since.
    public var backupURL: URL { target.appendingPathExtension("peering-backup") }

    public func isInstalled() -> Bool {
        guard let file = try? read(), let settings = try? JSONSerialization.jsonObject(with: file) as? [String: Any] else { return false }
        return ClaudeHookSettings.isInstalled(in: settings)
    }

    /// `prepare` runs once the file is known to be editable and before it is touched, so what the hooks point at exists first.
    public func install(command: String, beforeWriting prepare: () throws -> Void = {}) throws {
        let original = try read()
        let edited = try ClaudeHookSettingsEdit.installing(command: command, into: original ?? Data())
        try prepare()
        if edited != original { try write(edited, replacing: original) }
    }

    public func uninstall() throws {
        guard let original = try read() else { return }
        let edited = try ClaudeHookSettingsEdit.removing(from: original)
        if edited != original { try write(edited, replacing: original) }
    }

    /// Nil when there is no file.
    private func read() throws -> Data? {
        do {
            return try Data(contentsOf: url)
        } catch {
            if SettingsFileRead.isAbsence(error) { return nil }
            throw Failure.unreadable(error.localizedDescription)
        }
    }

    /// The safety copy is written first, and is the very bytes the edit was made from.
    private func write(_ edited: Data, replacing original: Data?) throws {
        let manager = FileManager.default
        try manager.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        let permissions = (try? manager.attributesOfItem(atPath: target.path))?[.posixPermissions]
        if let original, !original.isEmpty { try place(original, at: backupURL, permissions: permissions) }
        try place(edited, at: target, permissions: permissions)
    }

    private func place(_ data: Data, at destination: URL, permissions: Any?) throws {
        try data.write(to: destination, options: .atomic)
        if let permissions {
            try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: destination.path)
        }
    }
}
