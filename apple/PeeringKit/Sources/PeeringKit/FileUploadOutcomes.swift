/// How each upload to a path ended, so the screen that started one learns its own result. A shared "still writing" flag
/// could not tell one upload from another: a save in the file browser ended a chat attachment, and a cancelled upload
/// read as written because no failure was filed.
public struct FileUploadOutcomes: Equatable, Sendable {
    public enum Outcome: Equatable, Sendable {
        case written
        case failed(String)
        case cancelled
    }

    private var running: Set<String> = []
    private var ended: [String: Outcome] = [:]

    public init() {}

    /// Forgets how an earlier upload to the same path ended: the screen is waiting on this one.
    public mutating func begin(_ path: String) {
        ended.removeValue(forKey: path)
        running.insert(path)
    }

    /// Ignored for a path with no upload running: a late answer to an upload already ended, or a write this record was never told about.
    @discardableResult
    public mutating func finish(_ path: String, _ outcome: Outcome) -> Bool {
        guard running.remove(path) != nil else { return false }
        ended[path] = outcome
        return true
    }

    public func outcome(for path: String) -> Outcome? {
        ended[path]
    }

    public func isRunning(_ path: String) -> Bool {
        running.contains(path)
    }
}
