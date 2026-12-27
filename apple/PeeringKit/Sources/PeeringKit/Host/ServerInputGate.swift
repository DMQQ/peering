/// One server's input on its way to the Mac: let through, held until what it is for is ready, or refused for good once the server has stopped.
///
/// A stop releases everything the phones held down. Input of the stopped server's sessions keeps arriving for a moment after, and a key that went down then would stay down with nothing left to release it.
///
/// Pure. The caller holds its own lock around each call and delivers outside it.
public struct ServerInputGate<Command: Sendable>: Sendable {
    public typealias Hold = InputHoldQueue<Command>.Hold

    public enum Arrival: Sendable, Equatable {
        /// Nothing holds it: the caller decides whether it passes or begins a hold.
        case free
        case joinedHold
        /// Its server has stopped.
        case refused
    }

    private var holds = InputHoldQueue<Command>()
    private var isStopped = false
    private var deliveriesUnderWay = 0

    public init() {}

    public mutating func arrive(_ command: Command) -> Arrival {
        guard !isStopped else { return .refused }
        return holds.join(command) ? .joinedHold : .free
    }

    /// Nil when a hold was already in progress, which the command has then joined, and when the server has stopped, which drops it.
    public mutating func beginHold(with command: Command) -> Hold? {
        guard !isStopped else { return nil }
        return holds.begin(with: command)
    }

    /// The next command of a hold whose wait is over, as a delivery begun; nil ends the hold.
    public mutating func next(of hold: Hold) -> Command? {
        guard !isStopped, let command = holds.next(of: hold) else { return nil }
        deliveriesUnderWay += 1
        return command
    }

    public mutating func removeAll(of hold: Hold, where shouldRemove: (Command) -> Bool) {
        holds.removeAll(of: hold, where: shouldRemove)
    }

    /// False once the server has stopped. True is a delivery begun, to be ended with ``endDelivery()``.
    public mutating func beginDelivery() -> Bool {
        guard !isStopped else { return false }
        deliveriesUnderWay += 1
        return true
    }

    /// True when the stop overtook this delivery and no other is under way: what it pressed landed after the stop's release, so the release has to run once more.
    public mutating func endDelivery() -> Bool {
        deliveriesUnderWay -= 1
        return isStopped && deliveriesUnderWay == 0
    }

    /// For a client that has gone: what was held is dropped, and the gate stays open for the next one.
    public mutating func clientsLeft() {
        holds.reset()
    }

    public mutating func serverStopped() {
        isStopped = true
    }
}
