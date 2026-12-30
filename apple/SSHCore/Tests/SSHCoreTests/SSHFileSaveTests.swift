import Foundation
import Testing

@testable import SSHCore

@Suite("Saving over a file on a server")
struct SSHFileSaveTests {
    private struct Lost: Error, Equatable {}
    private struct Denied: Error, Equatable {}

    /// A server's folder, which can refuse a file or lose the link partway through one.
    private final class Folder: SSHWritableFiles {
        var files: [String: String] = [:]
        var privateFiles: Set<String> = []
        /// Decides by path what goes wrong with a write.
        var isRefused: (String) -> Bool = { _ in false }
        var isCutShort: (String) -> Bool = { _ in false }

        func exists(_ path: String) async -> Bool { files[path] != nil }

        func write(_ contents: Data, to path: String, asNewPrivateFile isNew: Bool) async throws {
            if isRefused(path) || (isNew && files[path] != nil) { throw SSHFileOpenRefused(underlying: Denied()) }
            let text = String(decoding: contents, as: UTF8.self)
            if isNew { privateFiles.insert(path) }
            files[path] = isCutShort(path) ? String(text.prefix(2)) : text
            if isCutShort(path) { throw Lost() }
        }

        func remove(_ path: String) async throws { files[path] = nil }
    }

    private let path = "/srv/app/run.sh"

    private func save(_ text: String, in folder: Folder) async throws {
        try await SSHFileSave(files: folder).replace(path, with: Data(text.utf8))
    }

    @Test("a finished save leaves the new version and nothing beside it")
    func aFinishedSave() async throws {
        let folder = Folder()
        folder.files[path] = "old version"
        try await save("new version", in: folder)
        #expect(folder.files == [path: "new version"])
    }

    @Test("a link lost partway through the file leaves the whole new version beside it, and says where")
    func aSaveCutShort() async throws {
        let folder = Folder()
        folder.files[path] = "old version"
        folder.isCutShort = { $0 == path }

        var message = ""
        do { try await save("new version", in: folder) } catch SSHSessionError.browse(let said) { message = said }

        let copy = try #require(folder.files.first { $0.key != path })
        #expect(copy.value == "new version")
        #expect(copy.key.hasPrefix("/srv/app/."))
        #expect(folder.privateFiles == [copy.key], "the copy of a private file must not be readable by others")
        #expect(message.contains(try #require(copy.key.split(separator: "/").last)))
    }

    @Test("a link or disk that fails before the file is opened leaves the old version whole")
    func aCopyThatFails() async throws {
        let folder = Folder()
        folder.files[path] = "old version"
        folder.isCutShort = { $0 != path }
        await #expect(throws: Lost.self) { try await save("new version", in: folder) }
        #expect(folder.files == [path: "old version"])
    }

    @Test("a file that may not be written is refused with the server's own reason, and no copy is left")
    func aReadOnlyFile() async throws {
        let folder = Folder()
        folder.files[path] = "old version"
        folder.isRefused = { $0 == path }
        await #expect(throws: Denied.self) { try await save("new version", in: folder) }
        #expect(folder.files == [path: "old version"])
    }

    @Test("a folder that takes no new files still lets a file in it be saved")
    func aFolderThatTakesNoFiles() async throws {
        let folder = Folder()
        folder.files[path] = "old version"
        folder.isRefused = { $0 != path }
        try await save("new version", in: folder)
        #expect(folder.files == [path: "new version"])
    }

    @Test("a new file is written once, with the server's usual access")
    func aNewFile() async throws {
        let folder = Folder()
        try await save("new version", in: folder)
        #expect(folder.files == [path: "new version"])
        #expect(folder.privateFiles.isEmpty)
    }

    @Test("two copies of one file never share a name", arguments: ["/srv/app/run.sh", "run.sh"])
    func copyNames(path: String) {
        let first = SSHFileSave.copyPath(for: path)
        #expect(first != SSHFileSave.copyPath(for: path))
        #expect(first.hasPrefix(path.replacingOccurrences(of: "run.sh", with: ".run.sh.peering-")))
    }

    @Test("a large write is given longer than a listing")
    func theDeadlineFollowsTheSize() {
        #expect(SSHSession.browseTimeout(for: .list) == .seconds(30))
        #expect(SSHSession.browseTimeout(for: .write(contents: Data())) == .seconds(30))
        #expect(SSHSession.browseTimeout(for: .write(contents: Data(count: 5_000_000))) == .seconds(230))
    }
}
