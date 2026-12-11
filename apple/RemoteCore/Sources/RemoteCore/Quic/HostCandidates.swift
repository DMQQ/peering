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
    public static func select(from addresses: [InterfaceAddress], port: UInt16, includeLocal: Bool) -> [String] {
        var local: [String] = []
        var global: [String] = []
        var tailnet: [String] = []
        for address in addresses {
            let entry = "\(address.host):\(port)"
            // Tailscale's own tunnel is the one tunnel worth offering: the phone reaches it when Tailscale runs there too.
            if AddressScope.isTailnet(address.host) {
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
        return [local, global, tailnet].flatMap { $0.prefix(perFamilyLimit) }
    }

    public static func current(port: UInt16, includeLocal: Bool) -> [String] {
        select(from: interfaceAddresses(), port: port, includeLocal: includeLocal)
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
