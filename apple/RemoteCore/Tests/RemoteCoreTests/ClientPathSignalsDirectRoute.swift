import Darwin
import Foundation

@testable import RemoteCore

/// The Mac as seen on its own network: a UDP forwarder bound to this machine's private IPv4 address, in front of the scripted Mac's loopback listener, that a test can switch off to make the direct path go silent. Loopback cannot stand in, since a peer announcing it is never probed.
final class DirectRoute: @unchecked Sendable {
    private let socket: Int32
    private let macPort: UInt16
    private let source: DispatchSourceRead
    /// Guards every property below.
    private let lock = NSLock()
    private var phone: sockaddr_in?
    private var forwarding = true
    private var forwarded = 0

    let host: String
    let port: UInt16

    /// This machine's first private IPv4 address that is not loopback, or nil on a machine with none.
    static var privateAddress: String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return nil }
        defer { freeifaddrs(list) }
        for entry in sequence(first: first, next: { $0.pointee.ifa_next }) {
            guard let address = entry.pointee.ifa_addr, address.pointee.sa_family == sa_family_t(AF_INET) else { continue }
            let octets = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { pointer in
                withUnsafeBytes(of: pointer.pointee.sin_addr.s_addr) { Array($0) }
            }
            let isPrivate = octets[0] == 10 || (octets[0] == 192 && octets[1] == 168) || (octets[0] == 172 && (16...31).contains(octets[1]))
            if isPrivate { return octets.map(String.init).joined(separator: ".") }
        }
        return nil
    }

    init?(forwardingTo macPort: UInt16) {
        guard let host = Self.privateAddress else { return nil }
        self.host = host
        self.macPort = macPort
        let fd = Darwin.socket(AF_INET, SOCK_DGRAM, 0)
        guard fd >= 0 else { return nil }
        var address = Self.address(host, port: 0)
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard bound == 0 else { close(fd); return nil }
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { _ = getsockname(fd, $0, &length) }
        }
        port = UInt16(bigEndian: address.sin_port)
        socket = fd
        source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: DispatchQueue(label: "test.direct-route"))
        source.setEventHandler { [weak self] in self?.readAll() }
        source.setCancelHandler { close(fd) }
        source.resume()
    }

    deinit { source.cancel() }

    var address: String { "\(host):\(port)" }
    var packetsForwarded: Int { lock.withLock { forwarded } }

    func forward(_ on: Bool) { lock.withLock { forwarding = on } }

    private func readAll() {
        var buffer = [UInt8](repeating: 0, count: 65_536)
        while true {
            var from = sockaddr_in()
            var length = socklen_t(MemoryLayout<sockaddr_in>.size)
            let count = withUnsafeMutablePointer(to: &from) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { recvfrom(socket, &buffer, buffer.count, MSG_DONTWAIT, $0, &length) }
            }
            guard count > 0 else { return }
            let fromMac = UInt16(bigEndian: from.sin_port) == macPort
            let destination: sockaddr_in? = lock.withLock {
                guard forwarding else { return nil }
                if fromMac { return phone }
                phone = from
                forwarded += 1
                return Self.address("127.0.0.1", port: macPort)
            }
            guard var target = destination else { continue }
            _ = withUnsafePointer(to: &target) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    sendto(socket, buffer, count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
    }

    private static func address(_ host: String, port: UInt16) -> sockaddr_in {
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr = in_addr(s_addr: inet_addr(host))
        return address
    }
}
