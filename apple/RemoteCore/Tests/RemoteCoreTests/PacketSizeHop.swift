import Darwin
import Foundation

@testable import RemoteCore

/// A UDP hop between a phone and a Mac on loopback that forwards both ways and drops any datagram over `limit` bytes of UDP payload, as a tunnel or a VPN with a small MTU does: a packet that fits still crosses, one that does not vanishes without a sound.
/// `@unchecked Sendable`: every mutable property is guarded by `lock`.
final class PacketSizeHop: @unchecked Sendable {
    let port: UInt16
    private let phoneSide: Int32
    private let macSide: Int32
    private let macPort: UInt16
    private let lock = NSLock()
    private var phone: sockaddr_in?
    private var running = true
    private var _limit: Int
    private var _dropped = 0
    private var _largestForwarded = 0

    init(forwardingTo macPort: UInt16, limit: Int) throws {
        self.macPort = macPort
        _limit = limit
        let phoneDescriptor = try Self.bound()
        phoneSide = phoneDescriptor
        macSide = try Self.bound()
        var address = sockaddr_in()
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        withUnsafeMutablePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { _ = getsockname(phoneDescriptor, $0, &length) } }
        port = UInt16(bigEndian: address.sin_port)
        Thread.detachNewThread { [self] in pump(from: phoneSide, towardMac: true) }
        Thread.detachNewThread { [self] in pump(from: macSide, towardMac: false) }
    }

    var limit: Int {
        get { lock.withLock { _limit } }
        set { lock.withLock { _limit = newValue } }
    }
    var dropped: Int { lock.withLock { _dropped } }
    var largestForwarded: Int { lock.withLock { _largestForwarded } }

    func stop() { lock.withLock { running = false } }

    private static func bound() throws -> Int32 {
        let descriptor = socket(AF_INET, SOCK_DGRAM, 0)
        var address = loopback(port: 0)
        let bound = withUnsafePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        guard descriptor >= 0, bound == 0 else { throw TestSetupError("the packet size hop could not bind") }
        var timeout = timeval(tv_sec: 0, tv_usec: 100_000)
        setsockopt(descriptor, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        return descriptor
    }

    private static func loopback(port: UInt16) -> sockaddr_in {
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
        return address
    }

    private func pump(from descriptor: Int32, towardMac: Bool) {
        var buffer = [UInt8](repeating: 0, count: 2048)
        while lock.withLock({ running }) {
            var from = sockaddr_in()
            var length = socklen_t(MemoryLayout<sockaddr_in>.size)
            let count = withUnsafeMutablePointer(to: &from) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { recvfrom(descriptor, &buffer, buffer.count, 0, $0, &length) } }
            guard count > 0 else { continue }
            let target: sockaddr_in? = lock.withLock {
                if towardMac { phone = from }
                guard count <= _limit else { _dropped += 1; return nil }
                _largestForwarded = max(_largestForwarded, count)
                return towardMac ? Self.loopback(port: macPort) : phone
            }
            guard var destination = target else { continue }
            let outgoing = towardMac ? macSide : phoneSide
            _ = withUnsafePointer(to: &destination) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    sendto(outgoing, buffer, count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
    }
}
