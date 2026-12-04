import Foundation
import Testing
@testable import PeeringKit

struct DiagnosticLogArchiveTests {
    private func makeArchive(maximumBytes: Int) -> DiagnosticLogArchive {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        return DiagnosticLogArchive(directory: directory, maximumBytes: maximumBytes)
    }

    @Test func linesComeBackInTheOrderTheyWereWritten() throws {
        let archive = makeArchive(maximumBytes: 10_000)
        try archive.append(["one", "two"])
        try archive.append(["three"])
        #expect(archive.contents() == "one\ntwo\nthree\n")
    }

    @Test func anEmptyArchiveReadsAsEmpty() {
        #expect(makeArchive(maximumBytes: 10_000).contents() == "")
    }

    @Test func theOldestTextIsDroppedOnceBothSegmentsAreFull() throws {
        let archive = makeArchive(maximumBytes: 20)
        for line in ["aaaaaaaaaa", "bbbbbbbbbb", "cccccccccc", "dddddddddd"] {
            try archive.append([line])
        }
        let kept = archive.contents()
        #expect(!kept.contains("aaaaaaaaaa"))
        #expect(kept.contains("dddddddddd"))
    }

    @Test func aMessageWithNewlinesStaysOneLine() {
        let line = DiagnosticLogLine.format(date: Date(timeIntervalSince1970: 0), category: "session", level: "ERROR", message: "a\nb")
        #expect(!line.contains("\n"))
        #expect(line.contains("[session]"))
    }

    @Test("clearing drops everything kept and the archive keeps working")
    func clearing() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let archive = DiagnosticLogArchive(directory: directory, maximumBytes: 100)
        try archive.append(["one", "two"])
        try archive.clear()
        #expect(archive.contents().isEmpty)
        try archive.append(["three"])
        #expect(archive.contents() == "three\n")
    }
}
