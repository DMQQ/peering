import Foundation

/// What listeners were last told against what the browser in use has found, across a browser being replaced.
///
/// A new browser starts from nothing, and one that finds nothing reports nothing, so the list has to be taken back by the clock. It is not taken back at once: a restart finds the same Macs again within a moment, and an empty list in between drew "no Macs" and back.
struct HostListReport: Sendable {
    /// How long the list told before a restart stands while the new browser has yet to find every Mac in it. Longer than the first wait before a browser that died is replaced, plus Bonjour's answer on a network that has the Mac.
    static let restartGrace: TimeInterval = 3

    private(set) var told: [DiscoveredHost] = []
    private var found: [DiscoveredHost] = []
    /// The number of the restart being waited out, so a wait that began for an earlier one ends nothing.
    private var awaited: Int?
    private var restarts = 0

    /// The browser in use reported its whole list.
    /// - Returns: the list to tell, or nil when there is nothing new to say.
    mutating func found(_ hosts: [DiscoveredHost]) -> [DiscoveredHost]? {
        found = hosts
        guard awaited != nil else { return hosts == told ? nil : tell() }
        // Held while a Mac told before is still missing: a browser reports each Mac as it finds it, and telling the first alone dropped the others from the list for a moment.
        let ids = Set(hosts.map(\.id))
        return told.allSatisfy({ ids.contains($0.id) }) ? tell() : nil
    }

    /// The browser was put away, to be replaced or not.
    /// - Returns: the number to hand ``graceEnded(_:)`` after ``restartGrace``, or nil when no wait is needed: nothing was told, or a wait is already running.
    mutating func browserWentAway() -> Int? {
        found = []
        guard awaited == nil, !told.isEmpty else { return nil }
        restarts += 1
        awaited = restarts
        return restarts
    }

    /// - Returns: what the browser in use has found, an empty list included, or nil when that restart was already answered.
    mutating func graceEnded(_ restart: Int) -> [DiscoveredHost]? {
        awaited == restart ? tell() : nil
    }

    /// Told even when equal to the list before a restart: the listener was told the search began again and is owed its answer.
    private mutating func tell() -> [DiscoveredHost] {
        awaited = nil
        told = found
        return found
    }
}
