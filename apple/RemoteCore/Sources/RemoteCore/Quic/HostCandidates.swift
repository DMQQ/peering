import Darwin
import Foundation

/// This end's own addresses, offered to the peer so it can try them: ICE's host candidates. Each is `host:port`, IPv6 unbracketed (``DirectCandidates/parse(_:)`` splits at the last colon).
public enum HostCandidates {
    public struct InterfaceAddress: Sendable, Equatable {
        public let interface: String
        public let host: String

        public init(interface: String, host: String) {
            self.interface = interface
            self.host = host
        }
    }

    /// Tunnels (VPN, iCloud Private Relay), Apple's peer-to-peer Wi-Fi and the coprocessor link: an address on one is not where the peer reaches this device.
    static let skippedInterfacePrefixes = ["utun", "ipsec", "awdl", "llw", "anpi"]

    /// Most a Mac announces. A shipped phone keeps only the first this many (``QuicDirectPathPolicy/announcedLimit``), so the list is built to fit and spends them by kind, not by position.
    static let announcedLimit = 8
    static let localShare = 3
    static let ipv6Share = 2
    static let tailnetShare = 2
    static let forwardShare = 1
    /// The phone's list.
    static let ipv6Limit = 4

    /// What this end offers, best path first by ``PathKind/rank``. `includeLocal` is for the Mac: its private and Tailscale addresses and `forward` (the router's port forward, `host:port`) are paths for the phone to try; the phone's are no use to a Mac that only knocks, so it offers global IPv6 alone.
    /// Each kind has a share of the eight so none starves another; slots a kind leaves unused go to private addresses, then IPv6. Physical interfaces come before bridges, which Internet Sharing makes the real path but a container bridge must not push the LAN address out of.
    /// `sendingFrom` goes first among the global ones: the peer's firewall and its echo match only the address a packet came from.
    public static func select(from addresses: [InterfaceAddress], port: UInt16, includeLocal: Bool, sendingFrom: String? = nil, forward: String? = nil) -> [String] {
        let global = globalIPv6Order(from: addresses, sendingFrom: sendingFrom).map { "\($0):\(port)" }
        guard includeLocal else { return Array(global.prefix(ipv6Limit)) }
        var physical: [String] = [], bridged: [String] = [], tailnetV4: [String] = [], tailnetV6: [String] = []
        var seen: Set<String> = []
        for address in addresses {
            let entry = "\(address.host):\(port)"
            guard seen.insert(entry).inserted else { continue }
            // Tailscale's own tunnel is the one tunnel worth offering: the phone reaches it when Tailscale runs there too. Its range on any other interface is an ISP router's carrier-grade NAT, the LAN.
            if isTailscaleTunnel(address) {
                if address.host.contains(":") { tailnetV6.append(entry) } else { tailnetV4.append(entry) }
            } else if isOffered(address), AddressScope(host: address.host) == .privateNetwork {
                if address.interface.hasPrefix("en") { physical.append(entry) } else { bridged.append(entry) }
            }
        }
        let local = physical + bridged
        let tailnet = tailnetV4 + tailnetV6
        let pools: [PathKind: [String]] = [.lan: local, .ipv6: global, .tailnet: tailnet, .forward: forward.map { [$0] } ?? []]
        let shares: [PathKind: Int] = [.lan: localShare, .ipv6: ipv6Share, .tailnet: tailnetShare, .forward: forwardShare]
        var counts = shares.reduce(into: [PathKind: Int]()) { $0[$1.key] = min($1.value, pools[$1.key]?.count ?? 0) }
        var spare = announcedLimit - counts.values.reduce(0, +)
        for kind in [PathKind.lan, .ipv6] {
            let extra = min(spare, (pools[kind]?.count ?? 0) - (counts[kind] ?? 0))
            counts[kind, default: 0] += extra
            spare -= extra
        }
        return pools.keys.sorted { $0.rank > $1.rank }.flatMap { (pools[$0] ?? []).prefix(counts[$0] ?? 0) }
    }

    /// The one order of this end's global IPv6 addresses: the one packets leave from first, then the rest as the interfaces list them. The announcement takes the first of these and the Mac knocks from the first eight, so every announced address is one it knocks from.
    static func globalIPv6Order(from addresses: [InterfaceAddress], sendingFrom: String?) -> [String] {
        var global: [String] = []
        for address in addresses where isOffered(address) && AddressScope(host: address.host) == .global && AddressScope.isNativeIPv6(address.host) && !global.contains(address.host) {
            global.append(address.host)
        }
        if let sendingFrom, let index = global.firstIndex(of: sendingFrom) { global.insert(global.remove(at: index), at: 0) }
        return global
    }

    private static func isOffered(_ address: InterfaceAddress) -> Bool {
        !skippedInterfacePrefixes.contains(where: address.interface.hasPrefix)
    }

    static func isTailscaleTunnel(_ address: InterfaceAddress) -> Bool {
        address.interface.hasPrefix("utun") && AddressScope.isInTailnetRange(address.host)
    }

    /// Whether this device has a Tailscale tunnel up right now.
    public static func thisDeviceOnTailnet() -> Bool {
        thisDeviceOnTailnet(interfaceAddresses())
    }

    static func thisDeviceOnTailnet(_ addresses: [InterfaceAddress]) -> Bool {
        addresses.contains(where: isTailscaleTunnel)
    }

    public static func current(port: UInt16, includeLocal: Bool, forward: String? = nil) -> [String] {
        select(from: interfaceAddresses(), port: port, includeLocal: includeLocal, sendingFrom: ipv6SendingAddress(), forward: forward)
    }

    /// Where this device's packets to the internet leave from: on macOS and iOS its newest temporary address (`net.inet6.ip6.prefer_tempaddr`), not the stable one. A UDP connect only asks the routing table; nothing is sent.
    static func ipv6SendingAddress() -> String? {
        let fd = socket(AF_INET6, SOCK_DGRAM, IPPROTO_UDP)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        guard let probe = QuicAddress(host: "2001:4860:4860::8888", port: 443) else { return nil }
        let connected = probe.withSockaddr { pointer, length in connect(fd, pointer, length) }
        guard connected == 0 else { return nil }
        var own = sockaddr_in6()
        var length = socklen_t(MemoryLayout<sockaddr_in6>.size)
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        let named = withUnsafeMutablePointer(to: &own) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { address in
                getsockname(fd, address, &length) == 0 && getnameinfo(address, length, &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0
            }
        }
        guard named else { return nil }
        return String(decoding: host.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
    }

    /// The global IPv6 addresses the Mac knocks from, in announce order.
    static func knockSources(from addresses: [InterfaceAddress], sendingFrom: String?) -> [in6_addr] {
        globalIPv6Order(from: addresses, sendingFrom: sendingFrom).prefix(announcedLimit).compactMap { host in
            var address = in6_addr()
            return inet_pton(AF_INET6, host, &address) == 1 ? address : nil
        }
    }

    static func interfaceAddresses() -> [InterfaceAddress] {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0, let first else { return [] }
        defer { freeifaddrs(first) }
        var found: [InterfaceAddress] = []
        for cursor in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let flags = Int32(cursor.pointee.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0, let address = cursor.pointee.ifa_addr else { continue }
            let family = Int32(address.pointee.sa_family)
            guard family == AF_INET || family == AF_INET6 else { continue }
            let length = socklen_t(family == AF_INET ? MemoryLayout<sockaddr_in>.size : MemoryLayout<sockaddr_in6>.size)
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, length, &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let text = String(decoding: host.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
            found.append(InterfaceAddress(interface: String(cString: cursor.pointee.ifa_name), host: text))
        }
        return found
    }
}
