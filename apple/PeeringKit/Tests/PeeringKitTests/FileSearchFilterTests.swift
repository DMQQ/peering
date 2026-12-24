import Testing
@testable import PeeringKit

struct FileSearchFilterTests {
    @Test func hiddenAndLibraryFilesAreLeftOutAndNameMatchesAtTheStartComeFirst() {
        let paths = [
            "/Users/a/Documents/old/my report.pdf",
            "/Users/a/Library/Caches/report.db",
            "/Users/a/.config/report",
            "/Users/a/report.txt",
            "/Users/a/Code/node_modules/report/index.js",
        ]
        #expect(FileSearchFilter.best(paths, home: "/Users/a", query: "report", limit: 10) == [
            "/Users/a/report.txt",
            "/Users/a/Documents/old/my report.pdf",
        ])
    }

    @Test func theListStopsAtTheLimit() {
        let paths = (0..<20).map { "/Users/a/file\($0)" }
        #expect(FileSearchFilter.best(paths, home: "/Users/a", query: "file", limit: 5).count == 5)
    }
}
