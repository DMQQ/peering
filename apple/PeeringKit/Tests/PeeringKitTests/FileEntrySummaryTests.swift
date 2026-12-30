import Foundation
import Testing

@testable import PeeringKit

@Suite("The plain line under a file's name")
struct FileEntrySummaryTests {
    @Test("a folder shows when it changed, or that it is a folder")
    func folder() {
        let date = Date(timeIntervalSince1970: 1_780_000_000)
        #expect(FileEntrySummary.plain(isDirectory: true, isSymlink: false, size: 0, modified: nil) == "Folder")
        #expect(FileEntrySummary.plain(isDirectory: true, isSymlink: false, size: 0, modified: date) == date.formatted(date: .abbreviated, time: .omitted))
    }

    @Test("a file shows its size and date, never a folder's zero")
    func file() {
        let date = Date(timeIntervalSince1970: 1_780_000_000)
        let size = Int64(2048).formatted(.byteCount(style: .file))
        #expect(FileEntrySummary.plain(isDirectory: false, isSymlink: false, size: 2048, modified: nil) == size)
        #expect(FileEntrySummary.plain(isDirectory: false, isSymlink: false, size: 2048, modified: date) == size + " · " + date.formatted(date: .abbreviated, time: .omitted))
    }

    @Test("an empty file says so instead of counting zero bytes")
    func emptyFile() {
        #expect(FileEntrySummary.plain(isDirectory: false, isSymlink: false, size: 0, modified: nil) == "Empty")
    }

    @Test("a link is an alias, as Finder calls it, with no size, since that is its path's length")
    func link() {
        #expect(FileEntrySummary.plain(isDirectory: false, isSymlink: true, size: 31, modified: .now) == "Alias")
    }
}
