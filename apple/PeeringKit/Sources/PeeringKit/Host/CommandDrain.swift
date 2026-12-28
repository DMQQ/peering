/// The commands of one kind running now, and whether a quit has closed the door on new ones.
///
/// For a command whose effect outlives the process: a quit closes this, waits until it is idle and only then runs its own undo, so nothing begun earlier can land after it.
///
/// Pure. The caller holds its own lock around each call and waits outside this.
public struct CommandDrain: Sendable, Equatable {
    private var running = 0
    private var isClosed = false

    public init() {}

    /// False once closed: the command must not start.
    public mutating func begin() -> Bool {
        guard !isClosed else { return false }
        running += 1
        return true
    }

    public mutating func end() {
        running -= 1
    }

    public mutating func close() {
        isClosed = true
    }

    public var isIdle: Bool { running == 0 }
}
