import Darwin
import Foundation
import Testing

@testable import PeeringKit

@Suite("Telling a regular file from one that blocks when opened")
struct RegularFileTests {
    private func scratchDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    @Test("a plain file is regular")
    func plainFile() throws {
        let directory = try scratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("note.txt")
        try Data("hi".utf8).write(to: file)
        #expect(RegularFile.exists(at: file))
    }

    @Test("a named pipe is not, so it is never opened")
    func namedPipe() throws {
        let directory = try scratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let pipe = directory.appendingPathComponent("pipe")
        #expect(mkfifo(pipe.path, 0o600) == 0)
        #expect(!RegularFile.exists(at: pipe))
    }

    @Test("a folder and a missing path are not")
    func folderAndMissing() throws {
        let directory = try scratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        #expect(!RegularFile.exists(at: directory))
        #expect(!RegularFile.exists(at: directory.appendingPathComponent("absent")))
    }
}
