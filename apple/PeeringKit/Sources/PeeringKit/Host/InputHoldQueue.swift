/// Input waiting for what it is for to be ready, kept in the order it came. One hold at a time: whatever arrives during it joins it.
///
/// Pure. The caller holds its own lock around each call and delivers outside it.
public struct InputHoldQueue<Command: Sendable>: Sendable {
    /// Which hold a wait belongs to. It stops meaning anything at the next ``reset()``.
    public struct Hold: Sendable, Equatable {
        fileprivate let generation: UInt64
    }

    /// Non-nil while a hold is in progress.
    private var held: [Command]?
    private var generation: UInt64 = 0

    public init() {}

    var isHolding: Bool { held != nil }

    /// True when a hold is in progress, which the command has then joined.
    public mutating func join(_ command: Command) -> Bool {
        guard held != nil else { return false }
        held?.append(command)
        return true
    }

    /// Nil when a hold was already in progress, which the command has then joined. One call for both, or a second hold replaced what the first held.
    public mutating func begin(with command: Command) -> Hold? {
        guard !join(command) else { return nil }
        held = [command]
        return Hold(generation: generation)
    }

    /// The next command to deliver once the wait is over, oldest first; nil ends the hold. Nil too after a reset, when anything held belongs to a later hold.
    public mutating func next(of hold: Hold) -> Command? {
        guard hold.generation == generation else { return nil }
        guard var queue = held, !queue.isEmpty else {
            held = nil
            return nil
        }
        let first = queue.removeFirst()
        held = queue
        return first
    }

    /// Takes back what a hold must not deliver after all.
    public mutating func removeAll(of hold: Hold, where shouldRemove: (Command) -> Bool) {
        guard hold.generation == generation else { return }
        held?.removeAll(where: shouldRemove)
    }

    /// For a client that has gone: what was held is dropped, and a hold still waiting delivers nothing when its wait ends.
    public mutating func reset() {
        held = nil
        generation &+= 1
    }
}
