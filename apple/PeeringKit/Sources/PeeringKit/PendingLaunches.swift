import Foundation

/// The apps this phone has asked the Mac to open and not yet seen arrive, so a second tap during a slow network is not a second request. An app has arrived once it is the one on screen; a request that never is answered stops counting after ``timeout``, so a lost message cannot lock a button.
public struct PendingLaunches: Sendable, Equatable {
    public static let timeout: TimeInterval = 8

    private var started: [String: Date] = [:]
    private var shownAtStart: [String: String] = [:]

    public init() {}

    public mutating func begin(_ bundleIdentifier: String, at now: Date, showing sourceID: String? = nil) {
        started[bundleIdentifier] = now
        shownAtStart[bundleIdentifier] = sourceID
    }

    /// Over when the app is the one shown, or when the picture has become another source than the one on screen at the ask: the Mac's list of apps lags a switch by seconds, and waiting for it to name the app kept the spinner up after the picture had changed.
    public func isPending(_ bundleIdentifier: String, shownApplication: String?, shownSourceID: String? = nil, at now: Date) -> Bool {
        guard let began = started[bundleIdentifier], shownApplication != bundleIdentifier else { return false }
        if let shownSourceID, let before = shownAtStart[bundleIdentifier], shownSourceID != before { return false }
        return now.timeIntervalSince(began) < Self.timeout
    }

    /// Whether any app is still being waited for.
    public func hasPending(at now: Date) -> Bool {
        started.values.contains { now.timeIntervalSince($0) < Self.timeout }
    }

    /// Forgets what has timed out. Changing the value is also what makes a view that shows a spinner look again.
    public mutating func prune(at now: Date) {
        started = started.filter { now.timeIntervalSince($0.value) < Self.timeout }
        shownAtStart = shownAtStart.filter { started[$0.key] != nil }
    }
}
