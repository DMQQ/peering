import Foundation

/// The apps this phone has asked the Mac to open and not yet seen arrive, so a second tap during a slow network is not a second request. An app has arrived once it is the one on screen; a request that never is answered stops counting after ``timeout``, so a lost message cannot lock a button.
public struct PendingLaunches: Sendable, Equatable {
    public static let timeout: TimeInterval = 8

    private var started: [String: Date] = [:]

    public init() {}

    public mutating func begin(_ bundleIdentifier: String, at now: Date) {
        started[bundleIdentifier] = now
    }

    public func isPending(_ bundleIdentifier: String, shownApplication: String?, at now: Date) -> Bool {
        guard let began = started[bundleIdentifier], shownApplication != bundleIdentifier else { return false }
        return now.timeIntervalSince(began) < Self.timeout
    }

    /// Whether any app is still being waited for.
    public func hasPending(at now: Date) -> Bool {
        started.values.contains { now.timeIntervalSince($0) < Self.timeout }
    }

    /// Forgets what has timed out. Changing the value is also what makes a view that shows a spinner look again.
    public mutating func prune(at now: Date) {
        started = started.filter { now.timeIntervalSince($0.value) < Self.timeout }
    }
}
