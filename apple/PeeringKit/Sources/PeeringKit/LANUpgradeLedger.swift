import Foundation

/// What has been spent on moving each Mac's session onto its own network, so the cooldown and the cap in ``LANUpgradePolicy`` have something to read.
///
/// Per Mac, not per session: the move replaces the session, so a failed LAN dial would otherwise forget it had just tried.
public struct LANUpgradeLedger: Sendable {
    private var lastAttemptAt: [String: Date] = [:]
    private var attempts: [String: Int] = [:]

    public init() {}

    /// Read without spending anything: a probe is free, a move is not.
    public func mayTry(hostID: String, path: ConnectionPath?, now: Date = .now) -> Bool {
        LANUpgradePolicy.shouldUpgrade(
            path: path,
            macVisibleOnLAN: true,
            secondsSinceLastAttempt: lastAttemptAt[hostID].map { now.timeIntervalSince($0) },
            attemptsOnThisNetwork: attempts[hostID] ?? 0
        )
    }

    /// The one place an attempt is spent, so every route to the LAN counts against the same cooldown and cap.
    public mutating func claim(hostID: String, path: ConnectionPath?, now: Date = .now) -> Bool {
        guard mayTry(hostID: hostID, path: path, now: now) else { return false }
        lastAttemptAt[hostID] = now
        attempts[hostID, default: 0] += 1
        return true
    }

    /// An attempt that landed on the LAN worked, so it says nothing against the next one: without this, three successful moves in one evening left a Mac that later dropped to the relay there for as long as the network stayed the same.
    public mutating func reachedLAN(hostID: String) {
        attempts[hostID] = nil
        lastAttemptAt[hostID] = nil
    }

    /// A different network is a new chance: what was counted against the last one says nothing about this one.
    public mutating func networkChanged() {
        attempts.removeAll()
    }
}
