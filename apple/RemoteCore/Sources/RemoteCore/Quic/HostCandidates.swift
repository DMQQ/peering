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
    static let perFamilyLimit = 4

    /// Local addresses first, then global IPv6, then Tailscale ones, in the order paths rank. `includeLocal` is for the Mac, whose private and Tailscale addresses are paths for the phone to try; the phone's are no use to a Mac that only knocks.
    /// `sendingFrom` goes first among the global ones: the peer's firewall and its echo match only the address a packet came from, and with several temporary addresses listed the one in use can be past the limit.
    public static func select(from addresses: [InterfaceAddress], port: UInt16, includeLocal: Bool, sendingFrom: String? = nil) -> [String] {
        var local: [String] = []
        var global: [String] = []
        var tailnet: [String] = []
        for address in addresses {
            let entry = "\(address.host):\(port)"
            // Tailscale's own tunnel is the one tunnel worth offering: the phone reaches it when Tailscale runs there too. Its range on any other interface is an ISP router's carrier-grade NAT, the LAN.
            if isTailscaleTunnel(address) {
                if includeLocal, !tailnet.contains(entry) { tailnet.append(entry) }
                continue
            }
            guard !skippedInterfacePrefixes.contains(where: address.interface.hasPrefix) else { continue }
            switch AddressScope(host: address.host) {
            case .privateNetwork where includeLocal && !local.contains(entry): local.append(entry)
            case .global where AddressScope.isNativeIPv6(address.host) && !global.contains(entry): global.append(entry)
            default: continue
            }
        }
        if let sendingFrom, let index = global.firstIndex(of: "\(sendingFrom):\(port)") {
            global.insert(global.remove(at: index), at: 0)
        }
        return [local, global, tailnet].flatMap { $0.prefix(perFamilyLimit) }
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

    public static func current(port: UInt16, includeLocal: Bool) -> [String] {
        select(from: interfaceAddresses(), port: port, includeLocal: includeLocal, sendingFrom: ipv6SendingAddress())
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

    /// The global IPv6 addresses offered, as the kernel takes them for a source.
    static func globalIPv6Addresses() -> [in6_addr] {
        select(from: interfaceAddresses(), port: 1, includeLocal: false).compactMap { entry in
            guard let parsed = DirectCandidates.parse(entry) else { return nil }
            var address = in6_addr()
            return inet_pton(AF_INET6, parsed.host, &address) == 1 ? address : nil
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
