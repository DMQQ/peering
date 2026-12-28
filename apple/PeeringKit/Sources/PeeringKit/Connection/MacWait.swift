/// A paired Mac the person tapped while nothing could reach it: which card says it is being looked for, and when the looking stops.
public struct MacWait: Equatable, Sendable {
    public enum Status: Equatable, Sendable {
        /// Dialled the moment the Mac is listed.
        case looking
        /// The wait ran its length. Nothing is dialled until the person asks again.
        case notFound
    }

    /// Long enough for a Mac that was just woken to announce itself, short enough that the person is still there to read the answer.
    public static let patience: Duration = .seconds(20)

    private enum State: Equatable, Sendable {
        case idle
        case looking(String, until: ContinuousClock.Instant)
        case notFound(String)
    }

    private var state = State.idle

    public init() {}

    /// What the card of `hostID` says, or nil when that Mac is not being waited for.
    public func status(of hostID: String) -> Status? {
        switch state {
        case .looking(hostID, _): .looking
        case .notFound(hostID): .notFound
        default: nil
        }
    }

    /// The person tapped `hostID` and nothing can reach it yet.
    /// - Returns: when to call ``timeRanOut(at:)``.
    public mutating func begin(hostID: String, at now: ContinuousClock.Instant) -> ContinuousClock.Instant {
        let deadline = now + Self.patience
        state = .looking(hostID, until: deadline)
        return deadline
    }

    /// The person stopped the wait or read its ending, or a dial took over.
    public mutating func clear() {
        state = .idle
    }

    /// The list of Macs on this network changed.
    /// - Returns: the Mac to dial, when the one being looked for is on the list. One already given up on is not dialled: its line is taken down, since it is no longer true.
    public mutating func listed(_ hostIDs: some Collection<String>) -> String? {
        switch state {
        case .looking(let hostID, _) where hostIDs.contains(hostID):
            state = .idle
            return hostID
        case .notFound(let hostID) where hostIDs.contains(hostID):
            state = .idle
            return nil
        default:
            return nil
        }
    }

    /// The timer set at ``begin(hostID:at:)`` fired. One left over from an earlier wait is before this wait's end and changes nothing.
    public mutating func timeRanOut(at now: ContinuousClock.Instant) {
        guard case .looking(let hostID, let deadline) = state, now >= deadline else { return }
        state = .notFound(hostID)
    }
}
