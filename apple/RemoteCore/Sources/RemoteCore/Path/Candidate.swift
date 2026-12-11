import Foundation

/// An address the peer may be reached at, with the kind of path it would be. The kind is decided once, here, from what is known where the address came from.
public struct Candidate: Sendable, Hashable {
    public let address: QuicAddress
    public let kind: PathKind

    public init(address: QuicAddress, kind: PathKind) {
        self.address = address
        self.kind = kind
    }

    /// What an address is, read from its text. A public IPv4 address means different things by source, so the caller names it: a router forward in an announcement, a punched mapping where the relay or the peer's own packets showed it. `onTailnet` is whether this device has a Tailscale address of its own (see ``AddressScope/isTailnet(_:thisDeviceOnTailnet:)``).
    public static func kind(of address: QuicAddress, publicIPv4: PathKind, onTailnet: Bool) -> PathKind {
        let host = address.hostText
        if AddressScope.isTailnet(host, thisDeviceOnTailnet: onTailnet) { return .tailnet }
        switch AddressScope(host: host) {
        case .privateNetwork: return .lan
        case .global: return AddressScope.isNativeIPv6(host) ? .ipv6 : publicIPv4
        case .loopback, .linkLocal, nil: return .punched
        }
    }

    /// An address the peer announced, or nil when it is not worth a knock or a probe: loopback, link-local, unparseable.
    public static func announced(_ address: QuicAddress, onTailnet: Bool) -> Candidate? {
        switch AddressScope(host: address.hostText) {
        case .privateNetwork, .global: return Candidate(address: address, kind: kind(of: address, publicIPv4: .forward, onTailnet: onTailnet))
        case .loopback, .linkLocal, nil: return nil
        }
    }
}
