import Foundation
import Testing

@testable import PeeringKit

struct ClipboardHistoryFileTests {
    private let directory = URL.temporaryDirectory.appending(path: "ClipboardHistoryFileTests-\(UUID().uuidString)")
    private let suite = "ClipboardHistoryFileTests-\(UUID().uuidString)"

    private func entry(_ text: String) -> ClipboardHistoryEntry {
        ClipboardHistoryEntry(text: text, at: Date(timeIntervalSince1970: 1_000))
    }

    private func withFile(_ body: (ClipboardHistoryFile, UserDefaults) throws -> Void) throws {
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        try body(ClipboardHistoryFile(directory: directory, defaults: defaults), defaults)
    }

    @Test func whatIsSavedIsLoadedAndLeftOutOfBackups() throws {
        try withFile { file, _ in
            #expect(try file.load() == [])
            let entries = [entry("a"), entry("b")]
            try file.save(entries)
            #expect(try file.load() == entries)
            #expect(try directory.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        }
    }

    @Test func anOlderBuildsHistoryMovesOutOfThePreferences() throws {
        try withFile { file, defaults in
            // The shape that build wrote.
            let old = #"[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","text":"old","at":700000000}]"#
            defaults.set(Data(old.utf8), forKey: ClipboardHistoryFile.oldKey)
            try file.save([entry("new")])

            #expect(try file.load().map(\.text) == ["new", "old"])
            #expect(!file.hasOldHistory)
            #expect(try file.load().map(\.text) == ["new", "old"])
        }
    }

    @Test func theOldCopyStaysWhenTheFileCannotBeWritten() throws {
        try withFile { file, defaults in
            defaults.set(try JSONEncoder().encode([entry("old")]), forKey: ClipboardHistoryFile.oldKey)
            // A file where the folder should be.
            try Data().write(to: directory)

            #expect(throws: (any Error).self) { try file.load() }
            #expect(file.hasOldHistory)
        }
    }

    @Test func aFileThatCannotBeReadIsNotTakenForAnEmptyHistory() throws {
        try withFile { file, _ in
            try file.save([entry("a")])
            let stored = directory.appending(path: "history.json").path
            try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: stored)
            #expect(throws: (any Error).self) { try file.load() }
        }
    }

    @Test func aDamagedFileStartsOver() throws {
        try withFile { file, _ in
            try file.save([entry("a")])
            try Data("{".utf8).write(to: directory.appending(path: "history.json"))
            #expect(try file.load() == [])
        }
    }
}
