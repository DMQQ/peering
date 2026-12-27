import Foundation
import PeeringKit

/// Writes Peering's hooks into Claude Code's settings, and takes them out again. Only ever called after the person said yes.
enum TerminalHookInstaller {
    enum Failure: LocalizedError {
        case unreadableSettings
        case unreadableFile(String)
        case unexpectedShape(String)

        var errorDescription: String? {
            switch self {
            case .unreadableSettings:
                String(localized: "Claude Code's settings.json is not valid JSON, so Peering left it alone.")
            case .unreadableFile(let reason):
                String(localized: "Claude Code's settings.json could not be read (\(reason)), so Peering left it alone.")
            case .unexpectedShape(let key):
                String(localized: "Claude Code's settings.json has an unexpected “\(key)”, so Peering left it alone.")
            }
        }
    }

    static var supportDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "pl.dmq.peering.host", isDirectory: true)
    }

    static var scriptURL: URL { supportDirectory.appendingPathComponent(ClaudeHookSettings.commandName) }

    private static var settings: ClaudeHookSettingsFile {
        ClaudeHookSettingsFile(url: URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".claude/settings.json"))
    }

    /// The command Claude Code runs, quoted because the folder has a space in it.
    static var command: String { "\"\(scriptURL.path)\"" }

    static func isInstalled() -> Bool { settings.isInstalled() }

    static func install() throws {
        try explaining { try settings.install(command: command, beforeWriting: writeScript) }
    }

    /// Takes out our entries and nothing else. The safety copy is never put back: the file may have changed since it was made.
    static func uninstall() throws {
        try explaining { try settings.uninstall() }
        try? FileManager.default.removeItem(at: scriptURL)
    }

    // MARK: - Files

    private static func explaining(_ change: () throws -> Void) throws {
        do {
            try change()
        } catch ClaudeHookSettingsEdit.Failure.unexpectedShape(let key) {
            throw Failure.unexpectedShape(key)
        } catch is ClaudeHookSettingsEdit.Failure {
            throw Failure.unreadableSettings
        } catch ClaudeHookSettingsFile.Failure.unreadable(let reason) {
            throw Failure.unreadableFile(reason)
        }
    }

    /// Silent when Peering is not running, so Claude Code falls back to its own prompt.
    private static func writeScript() throws {
        let script = """
        #!/bin/sh
        # Passes a Claude Code hook to Peering for Mac and prints the answer. Installed by Peering, removed with it.
        socket="\(TerminalHookServer.socketURL.path)"
        [ -S "$socket" ] || exit 0
        { cat; echo; } | /usr/bin/nc -U "$socket"
        """
        try FileManager.default.createDirectory(at: supportDirectory, withIntermediateDirectories: true)
        try Data((script + "\n").utf8).write(to: scriptURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)
    }
}
