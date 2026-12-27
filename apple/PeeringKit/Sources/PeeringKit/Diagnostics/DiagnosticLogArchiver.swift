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

    // `archive`, `repeats` and `timer` are guarded by `lock`.
    private let lock = NSLock()
    private var archive: DiagnosticLogArchive?
    private var repeats = DiagnosticLogRepeatFilter(after: Date())
    private var timer: DispatchSourceTimer?
    /// Every read of the log store runs here. Trap: `OSLogStore.getEntries` waits on logd over XPC and can take seconds; started from the app's init, the old `Task` loop inherited the main actor and froze the UI every 20 s, and the drain on entering the background got the phone killed by the watchdog (0x8BADF00D).
    private let queue = DispatchQueue(label: "pl.dmq.peering.log-archive", qos: .utility)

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
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: .seconds(Int(Self.interval.components.seconds)))
        timer.setEventHandler { [weak self] in self?.drainOnQueue() }
        lock.withLock { self.timer = timer }
        timer.resume()
    }

    /// Writes out everything logged since the last call, off the calling thread.
    public func drain() {
        queue.async { [self] in drainOnQueue() }
    }

    /// The same, waiting for it: only for a process about to end, where the drain must finish first.
    public func drainAndWait() {
        queue.sync { drainOnQueue() }
    }

    private func drainOnQueue() {
        dispatchPrecondition(condition: .onQueue(queue))
        let (archive, repeatsSoFar) = lock.withLock { (self.archive, repeats) }
        guard let archive else { return }
        var filter = repeatsSoFar
        do {
            let store = try OSLogStore(scope: .currentProcessIdentifier)
            let predicate = NSPredicate(format: "subsystem BEGINSWITH %@", Self.subsystemPrefix)
            // Trap: for this scope the position is not honoured on macOS or in the simulator, every read starts at the process's first entry, so what is new is decided by the filter and the date check below only spares composing old messages.
            let entries = try store.getEntries(at: store.position(date: filter.horizon), matching: predicate)
            var lines: [String] = []
            for case let entry as OSLogEntryLog in entries where entry.date > filter.horizon {
                let level = Self.name(of: entry.level)
                let message = entry.composedMessage
                let identity = DiagnosticLogRepeatFilter.Entry(date: entry.date, thread: entry.threadIdentifier, category: entry.category, level: level, message: message)
                guard filter.keeps(identity) else { continue }
                lines.append(DiagnosticLogLine.format(date: entry.date, category: entry.category, level: level, message: message))
            }
            filter.endRead()
            try archive.append(lines)
            lock.withLock { repeats = filter }
        } catch {
            // Reported through the log itself, so the next drain carries why this one failed.
            Logger(subsystem: Self.subsystemPrefix, category: "diagnostics").error("log archive drain failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Drains, then returns `header` followed by the archive as a file ready to share. Off the caller's thread, for the reason on `queue`.
    public func exportFile(header: String) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            // Someone is waiting: the queue's utility priority made this take far longer than the work.
            queue.async(qos: .userInitiated, flags: .enforceQoS) { [self] in
                let read = ContinuousClock().measure { drainOnQueue() }
                continuation.resume(with: Result { try writeExport(header: "\(header)\nLog read took \(read)") })
            }
        }
    }

    private func writeExport(header: String) throws -> URL {
        let body = DiagnosticLogLine.inTimeOrder(lock.withLock { archive }?.contents() ?? "")
        let stamp = Date().formatted(.iso8601.year().month().day().dateTimeSeparator(.standard).time(includingFractionalSeconds: false)).replacingOccurrences(of: ":", with: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Peering-logs-\(stamp).txt")
        try Data((header + "\n\n--- log ---\n" + body).utf8).write(to: url, options: .atomic)
        return url
    }

    /// Forgets the archive and everything logged until now, so the next export starts from this moment.
    public func clear() throws {
        let cutoff = Date()
        let archive = lock.withLock { () -> DiagnosticLogArchive? in
            repeats = DiagnosticLogRepeatFilter(after: cutoff)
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
