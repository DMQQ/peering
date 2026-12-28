/// Commands that arrived while the Mac's pasteboard was still being written, kept in order until the write is done.
///
/// A paste sent straight after a clipboard push must find what was pushed, and the pasteboard is written on the main thread without the connection's queue waiting for it.
///
/// Pure. Used on the connection's queue only.
public struct ClipboardWriteHold<Command: Sendable>: Sendable {
    public static var defaultCapacity: Int { 64 }

    private let capacity: Int
    private var writesInFlight = 0
    private var held: [Command] = []

    public init(capacity: Int = ClipboardWriteHold.defaultCapacity) {
        self.capacity = capacity
    }

    public var isWriting: Bool { writesInFlight > 0 }

    public mutating func writeBegan() {
        writesInFlight += 1
    }

    public mutating func writeFinished() {
        writesInFlight -= 1
    }

    /// True when the command was kept and must not run now. Past the capacity it runs at once: a peer cannot make this grow without bound.
    public mutating func hold(_ command: Command) -> Bool {
        guard isWriting, held.count < capacity else { return false }
        held.append(command)
        return true
    }

    /// Everything kept, oldest first, for the caller to run. One of them may begin another write, and those after it are then kept again in the same order.
    public mutating func takeHeld() -> [Command] {
        defer { held = [] }
        return held
    }
}
