import Foundation

/// A size-capped log kept on disk across launches: two segments, so the oldest text is dropped a half at a time and the file never needs managing.
public final class DiagnosticLogArchive: @unchecked Sendable {
    // Every access to the files goes through `lock`.
    private let lock = NSLock()
    private let directory: URL
    private let segmentLimit: Int

    private var current: URL { directory.appendingPathComponent("current.log") }
    private var previous: URL { directory.appendingPathComponent("previous.log") }

    /// `maximumBytes` is the whole archive; each of the two segments gets half.
    public init(directory: URL, maximumBytes: Int) {
        self.directory = directory
        self.segmentLimit = max(maximumBytes / 2, 1)
    }

    public func append(_ lines: [String]) throws {
        guard !lines.isEmpty else { return }
        let text = lines.joined(separator: "\n") + "\n"
        try lock.withLock {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try rotateIfFullLocked()
            if let handle = try? FileHandle(forWritingTo: current) {
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: Data(text.utf8))
            } else {
                try Data(text.utf8).write(to: current)
            }
        }
    }

    /// The oldest text first.
    public func contents() -> String {
        lock.withLock {
            [previous, current]
                .compactMap { try? String(contentsOf: $0, encoding: .utf8) }
                .joined()
        }
    }

    /// Drops everything kept so far.
    public func clear() throws {
        try lock.withLock {
            for file in [previous, current] where FileManager.default.fileExists(atPath: file.path) {
                try FileManager.default.removeItem(at: file)
            }
        }
    }

    private func rotateIfFullLocked() throws {
        let size = (try? current.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size >= segmentLimit else { return }
        try? FileManager.default.removeItem(at: previous)
        try FileManager.default.moveItem(at: current, to: previous)
    }
}
