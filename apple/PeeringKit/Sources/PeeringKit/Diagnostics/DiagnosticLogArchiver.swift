import Foundation
import OSLog

/// Copies this app's own `os.Logger` output into a ``DiagnosticLogArchive`` while it runs.
///
/// Trap: the system log can only be read for the current process on iOS, so a run's log is gone the moment it dies and cannot be fetched at the next launch. It has to be copied out while the app is alive: on a timer, when the app leaves the foreground, and before an export.
/// Values logged as private stay `<private>` in what this reads.
public final class DiagnosticLogArchiver: @unchecked Sendable {
    public static let shared = DiagnosticLogArchiver()

    private static let subsystemPrefix = "pl.dmq.peering"
    private static let interval: Duration = .seconds(20)
    private static let archiveBytes = 4_000_000

    // `archive`, `drainedUpTo` and `timer` are guarded by `lock`.
    private let lock = NSLock()
    private var archive: DiagnosticLogArchive?
    private var drainedUpTo = Date()
    private var timer: Task<Void, Never>?

    private init() {}

    /// Starts copying. `subject` names the folder under Application Support, as for ``CrashLog``.
    public func start(subject: String) {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }
        let directory = base.appendingPathComponent(subject, isDirectory: true).appendingPathComponent("Logs", isDirectory: true)
        let fresh = lock.withLock { () -> Bool in
            guard archive == nil else { return false }
            archive = DiagnosticLogArchive(directory: directory, maximumBytes: Self.archiveBytes)
            return true
        }
        guard fresh else { return }
        let task = Task { [weak self] in
            while !Task.isCancelled {
                self?.drain()
                try? await Task.sleep(for: Self.interval)
            }
        }
        lock.withLock { timer = task }
    }

    /// Writes out everything logged since the last call.
    public func drain() {
        let (archive, since) = lock.withLock { (self.archive, drainedUpTo) }
        guard let archive else { return }
        do {
            let store = try OSLogStore(scope: .currentProcessIdentifier)
            let predicate = NSPredicate(format: "subsystem BEGINSWITH %@", Self.subsystemPrefix)
            let entries = try store.getEntries(at: store.position(date: since), matching: predicate)
            var lines: [String] = []
            var newest = since
            for case let entry as OSLogEntryLog in entries where entry.date > since {
                lines.append(DiagnosticLogLine.format(
                    date: entry.date,
                    category: entry.category,
                    level: Self.name(of: entry.level),
                    message: entry.composedMessage
                ))
                newest = max(newest, entry.date)
            }
            try archive.append(lines)
            lock.withLock { drainedUpTo = newest }
        } catch {
            // Reported through the log itself, so the next drain carries why this one failed.
            Logger(subsystem: Self.subsystemPrefix, category: "diagnostics").error("log archive drain failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Drains, then returns `header` followed by the archive as a file ready to share.
    public func exportFile(header: String) throws -> URL {
        drain()
        let body = lock.withLock { archive }?.contents() ?? ""
        let stamp = Date().formatted(.iso8601.year().month().day().dateTimeSeparator(.standard).time(includingFractionalSeconds: false)).replacingOccurrences(of: ":", with: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Peering-logs-\(stamp).txt")
        try Data((header + "\n\n--- log ---\n" + body).utf8).write(to: url, options: .atomic)
        return url
    }

    /// Forgets the archive and everything logged until now, so the next export starts from this moment.
    public func clear() throws {
        let cutoff = Date()
        let archive = lock.withLock { () -> DiagnosticLogArchive? in
            drainedUpTo = cutoff
            return self.archive
        }
        try archive?.clear()
    }

    private static func name(of level: OSLogEntryLog.Level) -> String {
        switch level {
        case .debug: "DEBUG"
        case .info: "INFO"
        case .notice: "NOTICE"
        case .error: "ERROR"
        case .fault: "FAULT"
        default: "LOG"
        }
    }
}
