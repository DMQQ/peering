import Foundation
import Testing
@testable import PeeringKit

/// The file on disk, in a temporary folder of its own: what is written, what is kept as a safety copy, and what is never touched.
struct ClaudeHookSettingsFileTests {
    private let command = ClaudeHookSettingsEditTests.command
    private let original = ClaudeHookSettingsEditTests.plain

    /// A folder standing in for `~/.claude`, removed when the body returns.
    private func withFolder(_ body: (URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("peering-hook-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try body(folder)
    }

    private func text(_ url: URL) throws -> String { String(decoding: try Data(contentsOf: url), as: UTF8.self) }

    private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    @Test func installingWhereThereIsNoFileMakesOneAndNoSafetyCopy() throws {
        try withFolder { folder in
            let file = ClaudeHookSettingsFile(url: folder.appendingPathComponent("claude/settings.json"))
            #expect(!file.isInstalled())
            try file.install(command: command)
            #expect(file.isInstalled())
            #expect(try text(file.url) == ClaudeHookSettingsEditTests.install(""))
            #expect(!exists(file.backupURL))
        }
    }

    @Test func theSafetyCopyIsWhatTheWriteReplacedWithTheSamePermissions() throws {
        try withFolder { folder in
            let file = ClaudeHookSettingsFile(url: folder.appendingPathComponent("settings.json"))
            try Data(original.utf8).write(to: file.url)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.url.path)
            try file.install(command: command)
            #expect(try text(file.url) == ClaudeHookSettingsEditTests.install(original))
            #expect(file.backupURL.lastPathComponent == "settings.json.peering-backup")
            #expect(try text(file.backupURL) == original)
            for url in [file.url, file.backupURL] {
                #expect(try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int == 0o600)
            }
        }
    }

    @Test func uninstallingKeepsWhatChangedSinceAndNeverPutsAnOlderCopyBack() throws {
        try withFolder { folder in
            let file = ClaudeHookSettingsFile(url: folder.appendingPathComponent("settings.json"))
            try Data(original.utf8).write(to: file.url)
            try file.install(command: command)
            #expect(file.isInstalled())
            let editedLater = try text(file.url).replacingOccurrences(of: "\"opus\"", with: "\"sonnet\",\n  \"theme\": \"dark\"")
            try Data(editedLater.utf8).write(to: file.url)

            try file.uninstall()
            #expect(try text(file.url) == original.replacingOccurrences(of: "\"opus\"", with: "\"sonnet\",\n  \"theme\": \"dark\""))
            #expect(try text(file.backupURL) == editedLater)
            #expect(!file.isInstalled())
        }
    }

    @Test func aChangeThatChangesNothingWritesNothing() throws {
        try withFolder { folder in
            let file = ClaudeHookSettingsFile(url: folder.appendingPathComponent("settings.json"))
            try file.uninstall()
            #expect(!exists(file.url))

            try Data(original.utf8).write(to: file.url)
            try file.uninstall()
            #expect(try text(file.url) == original)
            #expect(!exists(file.backupURL))

            try file.install(command: command)
            try file.install(command: command)
            #expect(try text(file.backupURL) == original)
        }
    }

    @Test func aFileItCannotEditIsLeftExactlyAsItWas() throws {
        try withFolder { folder in
            let file = ClaudeHookSettingsFile(url: folder.appendingPathComponent("settings.json"))
            let commented = "// mine\n{\n  \"model\": \"opus\"\n}\n"
            try Data(commented.utf8).write(to: file.url)
            var prepared = false
            #expect(throws: ClaudeHookSettingsEdit.Failure.notJSON) {
                try file.install(command: command) { prepared = true }
            }
            #expect(throws: ClaudeHookSettingsEdit.Failure.notJSON) { try file.uninstall() }
            #expect(!prepared)
            #expect(try text(file.url) == commented)
            #expect(!exists(file.backupURL))
            #expect(!file.isInstalled())
        }
    }

    private struct ScriptFailure: Error {}

    @Test func nothingIsWrittenWhenTheStepBeforeTheWriteFails() throws {
        try withFolder { folder in
            let file = ClaudeHookSettingsFile(url: folder.appendingPathComponent("settings.json"))
            try Data(original.utf8).write(to: file.url)
            #expect(throws: ScriptFailure.self) {
                try file.install(command: command) { throw ScriptFailure() }
            }
            #expect(try text(file.url) == original)
            #expect(!exists(file.backupURL))
        }
    }

    @Test func aFileThatExistsButCannotBeReadIsNotTreatedAsEmpty() throws {
        try withFolder { folder in
            let file = ClaudeHookSettingsFile(url: folder.appendingPathComponent("settings.json"))
            try FileManager.default.createDirectory(at: file.url, withIntermediateDirectories: true)
            #expect(throws: ClaudeHookSettingsFile.Failure.self) { try file.install(command: command) }
            var isDirectory: ObjCBool = false
            #expect(FileManager.default.fileExists(atPath: file.url.path, isDirectory: &isDirectory) && isDirectory.boolValue)
        }
    }

    @Test func aLinkedSettingsFileStaysALinkAndItsSafetyCopySitsByTheRealFile() throws {
        try withFolder { folder in
            let dotfiles = folder.appendingPathComponent("dotfiles", isDirectory: true)
            try FileManager.default.createDirectory(at: dotfiles, withIntermediateDirectories: true)
            let real = dotfiles.appendingPathComponent("claude-settings.json")
            try Data(original.utf8).write(to: real)
            let link = folder.appendingPathComponent("settings.json")
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)

            let file = ClaudeHookSettingsFile(url: link)
            try file.install(command: command)
            #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link.path) == real.path)
            #expect(try text(real) == ClaudeHookSettingsEditTests.install(original))
            #expect(file.backupURL.deletingLastPathComponent().resolvingSymlinksInPath() == dotfiles.resolvingSymlinksInPath())
            #expect(try text(file.backupURL) == original)
        }
    }
}
