import Foundation

/// Which addresses are worth trying, and which path beats which. Borrowed from ICE's candidate-pair priority: the peer's own network first, then IPv6 (no NAT to keep a mapping open in), then a punched IPv4 mapping, then the user's Tailscale tunnel (which may itself be relayed by Tailscale).
extension QuicDirectPathPolicy {
    static let announcedLimit = 8

    /// Higher is better. The relay is below all of these.
    static func rank(_ address: QuicAddress) -> Int {
        let host = address.hostText
        if AddressScope.isTailnet(host) { return 1 }
        switch AddressScope(host: host) {
        case .privateNetwork: return 4
        case .global: return AddressScope.isNativeIPv6(host) ? 3 : 2
        case .loopback, .linkLocal, nil: return 0
        }
    }

    /// An address the peer announced that is worth a knock or a probe: one on its own network, or a global IPv6 one. A public IPv4 address is never taken from an announcement: the relay names the one that counts.
    static func isAnnounceable(_ address: QuicAddress) -> Bool {
        let host = address.hostText
        switch AddressScope(host: host) {
        case .privateNetwork: return true
        case .global: return AddressScope.isNativeIPv6(host)
        case .loopback, .linkLocal, nil: return false
        }
    }

    /// Whether `peer` is a better path than `current`: anything beats the relay.
    static func beats(_ peer: QuicAddress, _ current: QuicAddress?) -> Bool {
        guard let current else { return true }
        return rank(peer) > rank(current)
    }

    static func kind(of address: QuicAddress) -> ClientSession.DatagramPath {
        if AddressScope.isTailnet(address.hostText) { return .tailnet }
        return isLocal(address) ? .lan : .direct
    }

    /// Reachable only inside the network it belongs to. A Tailscale address is not: it is reached through the tunnel from anywhere.
    public static func isLocal(_ address: QuicAddress) -> Bool {
        let host = address.hostText
        return AddressScope(host: host) == .privateNetwork && !AddressScope.isTailnet(host)
    }

    static func isNativeIPv6(_ address: QuicAddress) -> Bool {
        AddressScope.isNativeIPv6(address.hostText)
    }

    static func text(_ address: QuicAddress) -> String {
        let host = address.hostText
        let bare = host.hasPrefix("::ffff:") ? String(host.dropFirst(7)) : host
        return "\(bare):\(address.port)"
    }
}
