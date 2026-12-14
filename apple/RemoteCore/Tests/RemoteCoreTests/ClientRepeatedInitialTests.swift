import Darwin
import Foundation
import Network
import Testing

@testable import RemoteCore

/// A UDP hop between the phone and the Mac that sends every phone packet twice and holds the Mac's first replies back, so the phone repeats its first flight as it does on a slow or lossy network.
private final class RepeatingHop: @unchecked Sendable {
    let port: UInt16
    private let phoneSide: Int32
    private let macSide: Int32
    private let macPort: UInt16
    private let heldFor: Duration
    /// Guards every property below.
    private let lock = NSLock()
    private var phone: sockaddr_in?
    private var running = true
    private var firstReplyAt: ContinuousClock.Instant?
    private var _phonePackets = 0
    var phonePackets: Int { lock.withLock { _phonePackets } }

    init(forwardingTo macPort: UInt16, holdingReplies heldFor: Duration) throws {
        self.macPort = macPort
        self.heldFor = heldFor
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

    func stop() {
        lock.withLock { running = false }
    }

    private static func bound() throws -> Int32 {
        let descriptor = socket(AF_INET, SOCK_DGRAM, 0)
        var address = loopback(port: 0)
        let bound = withUnsafePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        guard descriptor >= 0, bound == 0 else { throw TestSetupError("the repeating hop could not bind") }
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
            let bytes = Array(buffer[0..<count])
            if towardMac {
                lock.withLock { phone = from; _phonePackets += 1 }
                forward(bytes, from: macSide, to: Self.loopback(port: macPort))
                forward(bytes, from: macSide, to: Self.loopback(port: macPort))
            } else {
                deliverToPhone(bytes)
            }
        }
    }

    private func deliverToPhone(_ bytes: [UInt8]) {
        let (destination, wait) = lock.withLock { () -> (sockaddr_in?, Duration) in
            let now = ContinuousClock.now
            let start = firstReplyAt ?? now
            firstReplyAt = start
            return (phone, max(.zero, heldFor - (now - start)))
        }
        guard let destination else { return }
        DispatchQueue.global().asyncAfter(deadline: .now() + .milliseconds(Int(wait / .milliseconds(1)))) { [self] in
            forward(bytes, from: phoneSide, to: destination)
        }
    }

    private func forward(_ bytes: [UInt8], from descriptor: Int32, to destination: sockaddr_in) {
        var destination = destination
        _ = withUnsafePointer(to: &destination) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                sendto(descriptor, bytes, bytes.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
    }
}

extension ClientPairingTests.Reconnect {
    @Test func aSessionWhosePacketsArriveTwiceAndWhoseFirstRepliesAreLateOpensOneConnectionOnTheMac() async throws {
        try await withPairedMac { mac, session, log, _ in
            let hop = try RepeatingHop(forwardingTo: mac.port, holdingReplies: .milliseconds(1_500))
            defer { hop.stop() }
            let port = try #require(NWEndpoint.Port(rawValue: hop.port))
            let endpoint = NWEndpoint.hostPort(host: "127.0.0.1", port: port)
            let attempt = Task {
                await session.connect(to: .discovered(DiscoveredHost(
                    id: "paired-mac", name: "Scripted Mac", endpoint: endpoint,
                    protocolVersion: ProtocolInfo.version, interfaceCount: 1
                )), timeout: 10)
            }
            let control = try #require(await mac.nextConnection(), "the client never connected through the repeating hop")
            _ = try await greet(control, serverID: "paired-mac", alreadyPaired: true)
            await attempt.value

            try #require(await log.wait { $0.isReady }, "the session did not reach ready: \(log.phases)")
            #expect(hop.phonePackets > 1)
            #expect(await mac.nextConnection(within: 1) == nil, "a repeated first packet opened a second connection on the Mac")
        }
    }
}
