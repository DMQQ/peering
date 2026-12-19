import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("A folder listing is ordered and narrowed on the phone")
struct FolderArrangementTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private func entry(_ name: String, folder: Bool = false, size: Int64 = 0, hoursAgo: Double? = nil) -> RemoteDirectoryEntry {
        RemoteDirectoryEntry(
            name: name, isDirectory: folder, isSymlink: false, size: size, permissions: "rw-",
            modified: hoursAgo.map { now.addingTimeInterval(-$0 * 3600) }
        )
    }

    private func names(_ arrangement: FolderArrangement, _ entries: [RemoteDirectoryEntry]) -> [String] {
        arrangement.apply(to: entries, now: now, calendar: calendar).map(\.name)
    }

    private var sample: [RemoteDirectoryEntry] {
        [
            entry("b.mov", size: 400_000_000, hoursAgo: 2),
            entry("Docs", folder: true, hoursAgo: 50),
            entry("a.txt", size: 10, hoursAgo: 30),
            entry("c.png", size: 2_000, hoursAgo: nil),
            entry("Archive", folder: true, hoursAgo: 1),
        ]
    }

    @Test func theDefaultKeepsTheMacsOrder() {
        #expect(names(FolderArrangement(), sample) == ["b.mov", "Docs", "a.txt", "c.png", "Archive"])
    }

    @Test func sortingByNameKeepsFoldersAboveFiles() {
        var arrangement = FolderArrangement()
        arrangement.descending = true
        #expect(names(arrangement, sample) == ["Docs", "Archive", "c.png", "b.mov", "a.txt"])
    }

    @Test func sortingBySizeOrdersFilesAndLeavesFoldersByName() {
        var arrangement = FolderArrangement()
        arrangement.order = .size
        arrangement.descending = true
        #expect(names(arrangement, sample) == ["Docs", "Archive", "b.mov", "c.png", "a.txt"])
    }

    @Test func sortingByDateGivesNewestFirstAndUndatedLast() {
        var arrangement = FolderArrangement()
        arrangement.order = .modified
        arrangement.descending = true
        #expect(names(arrangement, sample) == ["Archive", "Docs", "b.mov", "a.txt", "c.png"])
    }

    @Test func sortingByKindGroupsExtensions() {
        var arrangement = FolderArrangement()
        arrangement.order = .kind
        // mov, png, txt
        #expect(names(arrangement, sample) == ["Archive", "Docs", "b.mov", "c.png", "a.txt"])
    }

    @Test func theTodayChipKeepsOnlyWhatChangedOnTheDay() {
        var arrangement = FolderArrangement()
        arrangement.modifiedToday = true
        #expect(names(arrangement, sample) == ["b.mov", "Archive"])
    }

    @Test func theLargeChipKeepsOnlyBigFilesNotFolders() {
        var arrangement = FolderArrangement()
        arrangement.largeOnly = true
        #expect(names(arrangement, sample) == ["b.mov"])
    }

    @Test func theChipsCombine() {
        var arrangement = FolderArrangement()
        arrangement.modifiedToday = true
        arrangement.largeOnly = true
        #expect(names(arrangement, sample) == ["b.mov"])
        #expect(!arrangement.isDefault)
    }
}
