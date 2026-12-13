#if DEBUG
import Foundation
import RemoteCore

/// A made-up project folder and file for canvases. Every name is invented.
enum FilesPreviewData {
    static let folder = "/Users/demo/orders-service"

    static let entries: [RemoteDirectoryEntry] = [
        entry("Sources", isDirectory: true, permissions: "drwxr-xr-x", daysAgo: 1),
        entry("Assets", isDirectory: true, permissions: "drwxr-xr-x", daysAgo: 12),
        entry("README.md", size: 4_120, permissions: "-rw-r--r--", hoursAgo: 3),
        entry("build.sh", size: 912, permissions: "-rwxr-xr-x", hoursAgo: 30),
        entry("release-notes.pdf", size: 2_480_000, permissions: "-rw-r--r--", daysAgo: 4),
        entry("logo.png", size: 318_000, permissions: "-rw-r--r--", daysAgo: 9),
        RemoteDirectoryEntry(
            name: "current", isDirectory: true, isSymlink: true, size: 0,
            permissions: "lrwxr-xr-x", modified: .now.addingTimeInterval(-7_200)
        ),
        entry(".env.example", size: 210, permissions: "-rw-r--r--", daysAgo: 40),
    ]

    static let directory = RemoteDirectory(entries: entries, isTruncated: false)

    static let readme = RemoteFilePreview(
        terminalID: UUID(),
        path: folder + "/README.md",
        kind: .text,
        totalBytes: sampleText.utf8.count,
        data: Data(sampleText.utf8),
        isComplete: true
    )

    static let longFile = RemoteFilePreview(
        terminalID: UUID(),
        path: folder + "/Sources/server.log",
        kind: .text,
        totalBytes: 48_000_000,
        data: Data(sampleText.utf8),
        isComplete: true
    )

    private static let sampleText = """
    # orders-service

    Takes orders from the storefront, prices them, and hands them to the warehouse queue.

    ## Running locally

    Run `npm install`, copy `.env.example` to `.env`, then `npm run dev`.
    """

    private static func entry(
        _ name: String, isDirectory: Bool = false, size: Int64 = 0, permissions: String,
        hoursAgo: Double = 0, daysAgo: Double = 0
    ) -> RemoteDirectoryEntry {
        RemoteDirectoryEntry(
            name: name, isDirectory: isDirectory, isSymlink: false, size: size, permissions: permissions,
            modified: .now.addingTimeInterval(-(hoursAgo * 3_600 + daysAgo * 86_400))
        )
    }
}
#endif
