import Foundation
import RemoteCore

/// The Macs that were never told to forget this phone's push token, because Disconnect was pressed on a session that had already dropped or the request did not get out.
public struct PushForgetDebt: Sendable, Equatable {
    public private(set) var hostIDs: Set<String>

    public init(data: Data?) {
        hostIDs = data.flatMap { try? JSONDecoder().decode(Set<String>.self, from: $0) } ?? []
    }

    public mutating func owe(_ hostID: String) { hostIDs.insert(hostID) }

    public mutating func clear(_ hostID: String) { hostIDs.remove(hostID) }

    public func owes(_ hostID: String) -> Bool { hostIDs.contains(hostID) }

    public func encoded() -> Data? { try? JSONEncoder().encode(hostIDs) }
}

public enum PushForgetPolicy {
    /// Between two tries at one Mac, so a Mac that is asleep is not dialled at every foreground.
    public static let retryInterval: TimeInterval = 60

    /// Whether to dial `hostID` now to deliver the forget. The relay is never a way: it spends the user's relay time on a request that can wait for the next free path.
    public static func shouldTry(
        hostID: String,
        debt: PushForgetDebt,
        reachableBy: Set<PathKind>,
        lastAttempt: Date?,
        now: Date,
        realSessionOpen: Bool
    ) -> Bool {
        guard debt.owes(hostID), !realSessionOpen else { return false }
        guard !reachableBy.subtracting([.relay]).isEmpty else { return false }
        guard let lastAttempt else { return true }
        return now.timeIntervalSince(lastAttempt) >= retryInterval
    }
}
