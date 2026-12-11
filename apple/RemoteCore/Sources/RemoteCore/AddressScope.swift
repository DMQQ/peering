import Darwin
import Foundation

/// Where a numeric address can be reached from, for deciding which addresses an end offers and which it tries. IPv4 may be written v4-mapped (`::ffff:a.b.c.d`), and IPv6 may carry a `%interface`.
public enum AddressScope: Sendable, Equatable {
    case loopback
    /// `169.254.0.0/16` and `fe80::/10`: meaningless without the interface, so never offered.
    case linkLocal
    /// RFC 1918, carrier-grade `100.64.0.0/10` and IPv6 unique local `fc00::/7`: reachable only inside one network.
    case privateNetwork
    case global

    /// `nil` for anything that is not a numeric unicast address.
    public init?(host: String) {
        let bare = host.split(separator: "%", maxSplits: 1).first.map(String.init) ?? host
        let unmapped = bare.lowercased().hasPrefix("::ffff:") && bare.contains(".") ? String(bare.dropFirst(7)) : bare
        var v4 = in_addr()
        var v6 = in6_addr()
        if inet_pton(AF_INET, unmapped, &v4) == 1 {
            guard let scope = Self.scope(ipv4: unmapped) else { return nil }
            self = scope
        } else if inet_pton(AF_INET6, unmapped, &v6) == 1 {
            guard let scope = Self.scope(ipv6: v6) else { return nil }
            self = scope
        } else {
            return nil
        }
    }

    /// An address on a Tailscale network: `100.64.0.0/10` or `fd7a:115c:a1e0::/48`. Reached through the user's own Tailscale tunnel when it runs on both devices, so it is a path of its own rather than the Mac's LAN. The IPv4 range is carrier-grade NAT space too, so a rare non-Tailscale address there is taken for one.
    public static func isTailnet(_ host: String) -> Bool {
        let bare = (host.split(separator: "%", maxSplits: 1).first.map(String.init) ?? host).lowercased()
        let unmapped = bare.hasPrefix("::ffff:") && bare.contains(".") ? String(bare.dropFirst(7)) : bare
        if DirectCandidates.isCarrierGradeNAT(ipv4: unmapped) { return true }
        var v6 = in6_addr()
        guard inet_pton(AF_INET6, unmapped, &v6) == 1 else { return false }
        let prefix: [UInt8] = [0xfd, 0x7a, 0x11, 0x5c, 0xa1, 0xe0]
        return withUnsafeBytes(of: v6) { Array($0.prefix(6)) } == prefix
    }

    /// Whether the address is IPv6 proper, not IPv4 written in IPv6 form.
    public static func isNativeIPv6(_ host: String) -> Bool {
        host.contains(":") && !host.contains(".")
    }

    private static func scope(ipv4 address: String) -> AddressScope? {
        let octets = address.split(separator: ".").compactMap { UInt8($0) }
        guard octets.count == 4 else { return nil }
        switch (octets[0], octets[1]) {
        case (0, _), (127, _): return .loopback
        case (169, 254): return .linkLocal
        case (224...255, _): return nil
        default: return DirectCandidates.isPubliclyRoutable(ipv4: address) ? .global : .privateNetwork
        }
    }

    private static func scope(ipv6 address: in6_addr) -> AddressScope? {
        let bytes = withUnsafeBytes(of: address) { Array($0) }
        if bytes.dropLast().allSatisfy({ $0 == 0 }) { return bytes[15] == 1 ? .loopback : nil }
        switch bytes[0] {
        case 0xfe where bytes[1] & 0xc0 == 0x80: return .linkLocal
        case 0xfc, 0xfd: return .privateNetwork
        case 0x20...0x3f: return .global
        default: return nil
        }
    }
}
