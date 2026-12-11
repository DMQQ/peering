import Foundation

/// Which addresses are worth trying, and which path beats which, by ``PathKind``.
extension QuicDirectPathPolicy {
    static let announcedLimit = 8

    /// What a path to `address` would be: as announced, when the peer named it; otherwise as observed, where a public IPv4 address is a punched mapping.
    func kind(of address: QuicAddress) -> PathKind {
        announced.first { $0.address == address }?.kind
            ?? Candidate.kind(of: address, publicIPv4: .punched, onTailnet: onTailnet)
    }

    /// Whether `peer` is a better path than `current`: anything beats the relay.
    func beats(_ peer: QuicAddress, _ current: QuicAddress?) -> Bool {
        guard let current else { return true }
        return kind(of: peer).rank > kind(of: current).rank
    }

    /// The kind of the path in use, nil while on the relay.
    public var directKind: PathKind? { direct.map(kind(of:)) }

    static func isNativeIPv6(_ address: QuicAddress) -> Bool {
        AddressScope.isNativeIPv6(address.hostText)
    }

    static func text(_ address: QuicAddress) -> String {
        let host = address.hostText
        let bare = host.hasPrefix("::ffff:") ? String(host.dropFirst(7)) : host
        return "\(bare):\(address.port)"
    }
}
