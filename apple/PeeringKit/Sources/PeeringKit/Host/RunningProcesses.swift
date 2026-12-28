/// The processes started and not yet seen to exit, and whether another may start: none does once quit has begun.
///
/// Pure. The caller holds its own lock around each call, asks ``acceptsLaunches`` before it launches and hands over what it launched after: quit can begin between the two.
public struct RunningProcesses<Process: Sendable>: Sendable {
    public private(set) var running: [Process] = []
    public private(set) var quitBegun = false

    public init() {}

    public var acceptsLaunches: Bool { !quitBegun }

    /// False when quit began while the process was being launched: the quit never saw it, so the caller ends it now.
    public mutating func started(_ process: Process, hasExited: (Process) -> Bool) -> Bool {
        guard !quitBegun else { return false }
        running.removeAll(where: hasExited)
        running.append(process)
        return true
    }

    /// Everything to end. A process whose exit a quit ending it reports would otherwise be answered with a new one, started with nobody left to end it.
    public mutating func beginQuit() -> [Process] {
        quitBegun = true
        return running
    }
}
