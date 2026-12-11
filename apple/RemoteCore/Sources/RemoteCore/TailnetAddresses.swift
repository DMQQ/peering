import Foundation

/// Which of a Mac's announced addresses are worth keeping to dial it over Tailscale next time, without the relay.
public enum TailnetAddresses {
    /// At most this many are kept: one per address family is all a dial tries.
    public static let limit = 2

    /// The Tailscale entries of `announced` (`host:port` each), IPv4 first since every tailnet routes it.
    public static func pick(from announced: [String]) -> [String] {
        let tailnet = announced.filter { entry in
            DirectCandidates.parse(entry).map { AddressScope.isInTailnetRange($0.host) } ?? false
        }
        let ipv4 = tailnet.filter { DirectCandidates.parse($0)?.host.contains(":") == false }
        let ipv6 = tailnet.filter { !ipv4.contains($0) }
        return Array((ipv4 + ipv6).prefix(limit))
    }

    /// A typed address that connected joins what the Mac announced, first in its family, instead of replacing it.
    public static func adding(typed entry: String, to remembered: [String]) -> [String] {
        pick(from: [entry] + remembered.filter { $0 != entry })
    }
}
