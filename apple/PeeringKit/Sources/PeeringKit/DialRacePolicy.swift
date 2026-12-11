import Foundation

/// Who wins a dial that tries a free route (the Mac's own network, or its Tailscale address) and the relay together.
///
/// The relay used to win by being first to answer, and a Mac on Wi-Fi that was slow to wake or to finish its handshake lost by a few hundred milliseconds. The session then sat on a metered relay in another country, and the handover back only runs before a first picture arrives.
public enum DialRacePolicy {
    /// How long a relay that is already ready waits for a LAN dial still in progress.
    public static let lanGrace: TimeInterval = 0.8

    /// - Parameters:
    ///   - ready: the paths that have completed their handshake.
    ///   - failed: the paths that have given up.
    ///   - relayReadyFor: how long the relay has been ready, nil if it is not.
    /// - Returns: the winning path, or nil while the race should keep waiting.
    public static func winner(
        ready: Set<ConnectionPath>,
        failed: Set<ConnectionPath>,
        relayReadyFor: TimeInterval?
    ) -> ConnectionPath? {
        // The free routes: the Mac's own network, or its Tailscale address dialled directly.
        if ready.contains(.lan) { return .lan }
        if ready.contains(.direct) { return .direct }
        guard ready.contains(.relay), let waited = relayReadyFor else { return nil }
        if failed.contains(.lan) || failed.contains(.direct) || waited >= lanGrace { return .relay }
        return nil
    }
}
