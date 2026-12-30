import Darwin
import Foundation
import Testing

@testable import RemoteCore

@Suite("Host candidates follow the address packets leave from")
struct CandidateFreshnessTests {
    private func address(_ host: String, on interface: String = "en0") -> HostCandidates.InterfaceAddress {
        HostCandidates.InterfaceAddress(interface: interface, host: host)
    }

    @Test("the address this device sends from is offered first, even when old temporary ones would push it past the limit")
    func sendingAddressFirst() {
        let listed = ["2001:db8::1", "2001:db8::a1", "2001:db8::a2", "2001:db8::a3", "2001:db8::a4"].map { address($0) }
        let offered = HostCandidates.select(from: listed, port: 4433, includeLocal: false, sendingFrom: "2001:db8::a4")
        #expect(offered.first == "2001:db8::a4:4433")
        #expect(offered.count == 4)
        #expect(!offered.contains("2001:db8::a3:4433"))
    }

    @Test("a sending address on a tunnel is not offered, and the order is left alone")
    func sendingAddressOnATunnelIgnored() {
        let listed = [address("2001:db8::1"), address("2001:db8::2"), address("2001:db8::99", on: "utun3")]
        let offered = HostCandidates.select(from: listed, port: 4433, includeLocal: false, sendingFrom: "2001:db8::99")
        #expect(offered == ["2001:db8::1:4433", "2001:db8::2:4433"])
    }

    @Test("the sending address goes first among the global ones, never ahead of the LAN")
    func sendingAddressStaysBehindTheLAN() {
        let listed = [address("192.168.1.20"), address("2001:db8::1"), address("2001:db8::2")]
        let offered = HostCandidates.select(from: listed, port: 4433, includeLocal: true, sendingFrom: "2001:db8::2")
        #expect(offered == ["192.168.1.20:4433", "2001:db8::2:4433", "2001:db8::1:4433"])
    }

    @Test("this machine's sending address is a global IPv6 address", .enabled(if: HostCandidates.ipv6SendingAddress() != nil, "this machine has no IPv6 route"))
    func liveSendingAddress() throws {
        let sending = try #require(HostCandidates.ipv6SendingAddress())
        #expect(AddressScope.isNativeIPv6(sending))
        #expect(AddressScope(host: sending) == .global)
    }
}

@Suite("Candidates are checked again while a session runs")
struct CandidateRecheckTests {
    private let relay = QuicAddress.fixture("203.0.113.9:30190")

    private func rechecks(_ role: QuicDirectPathPolicy.Role, after elapsed: Duration) -> Int {
        let start = ContinuousClock.now
        var policy = QuicDirectPathPolicy(role: role, relay: relay, now: start)
        var count = 0
        var now = start
        while now - start < elapsed {
            now += QuicDirectPathPolicy.directCheckInterval
            count += policy.checkPath(now: now, silence: .zero).filter { $0 == .recheckCandidates }.count
        }
        return count
    }

    @Test("both ends ask for a recheck once a minute, not before")
    func oncePerMinute() {
        for role in [QuicDirectPathPolicy.Role.dialer, .listener] {
            #expect(rechecks(role, after: .seconds(59)) == 0)
            #expect(rechecks(role, after: .seconds(60)) == 1)
            #expect(rechecks(role, after: .seconds(180)) == 3)
        }
    }
}

@Suite("NAT classification against servers on this machine", .serialized)
struct NATProbeLoopbackTests {
    @Test("the same public port from both servers is an easy NAT")
    func easy() throws {
        let first = try FakeSTUNServer(answer: .asSeen)
        let second = try FakeSTUNServer(answer: .asSeen)
        #expect(NATProbe.ask([first.address, second.address], timeout: 1) == .easy)
    }

    @Test("a second server seeing another port is a hard NAT, with the distance")
    func hard() throws {
        let first = try FakeSTUNServer(answer: .asSeen)
        let second = try FakeSTUNServer(answer: .portShiftedBy(7))
        #expect(NATProbe.ask([first.address, second.address], timeout: 1) == .hard(portDelta: 7))
    }

    @Test("a second server seeing another public address is a carrier pool, whatever the ports")
    func addressVaries() throws {
        let first = try FakeSTUNServer(answer: .asSeen)
        let second = try FakeSTUNServer(answer: .fromAddress(0xCB00_7105))
        #expect(NATProbe.ask([first.address, second.address], timeout: 1) == .addressVaries)
    }

    @Test("one server silent leaves the NAT unknown rather than guessed")
    func silentServer() throws {
        let first = try FakeSTUNServer(answer: .asSeen)
        let second = try FakeSTUNServer(answer: .never)
        #expect(NATProbe.ask([first.address, second.address], timeout: 0.3) == .unknown)
    }
}

@Suite("NAT kinds in analytics")
struct NATAnalyticsTests {
    @Test("a carrier pool is named and carries no port distance")
    func addressVaries() {
        let mapping = NATMapping.classify(answers: [("198.51.100.4", 4000), ("198.51.100.9", 4000)], ownAddresses: [])
        #expect(mapping == .addressVaries)
        #expect(mapping.analyticsName == "address_varies")
        #expect(mapping.analyticsPortDelta == nil)
    }
}

/// A STUN server on 127.0.0.1 that answers each Binding request with a mapped address of the test's choosing.
private final class FakeSTUNServer: @unchecked Sendable {
    enum Answer: Sendable {
        case asSeen
        case portShiftedBy(Int)
        case fromAddress(UInt32)
        case never
    }

    let address: sockaddr_in
    private let fd: Int32

    init(answer: Answer) throws {
        let descriptor = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        var bound = sockaddr_in()
        bound.sin_family = sa_family_t(AF_INET)
        bound.sin_addr.s_addr = inet_addr("127.0.0.1")
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let ready = withUnsafeMutablePointer(to: &bound) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(descriptor, $0, length) == 0 && getsockname(descriptor, $0, &length) == 0
            }
        }
        guard ready else {
            close(descriptor)
            throw POSIXError(.EADDRNOTAVAIL)
        }
        address = bound
        fd = descriptor
        var wait = timeval(tv_sec: 3, tv_usec: 0)
        setsockopt(descriptor, SOL_SOCKET, SO_RCVTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size))
        Thread.detachNewThread { Self.serve(descriptor, answer: answer) }
    }

    deinit { close(fd) }

    private static func serve(_ fd: Int32, answer: Answer) {
        var buffer = [UInt8](repeating: 0, count: 576)
        var from = sockaddr_in()
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let read = withUnsafeMutablePointer(to: &from) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { recvfrom(fd, &buffer, buffer.count, 0, $0, &length) }
        }
        guard read >= 20 else { return }
        var port = Int(UInt16(bigEndian: from.sin_port))
        var host = UInt32(bigEndian: from.sin_addr.s_addr)
        switch answer {
        case .asSeen: break
        case .portShiftedBy(let delta): port += delta
        case .fromAddress(let other): host = other
        case .never: return
        }
        let xorPort = UInt16(port) ^ 0x2112
        let xorHost = host ^ 0x2112_A442
        var reply: [UInt8] = [0x01, 0x01, 0x00, 0x0c, 0x21, 0x12, 0xa4, 0x42] + buffer[8..<20]
        reply += [0x00, 0x20, 0x00, 0x08, 0x00, 0x01, UInt8(xorPort >> 8), UInt8(xorPort & 0xff)]
        reply += [24, 16, 8, 0].map { UInt8((xorHost >> UInt32($0)) & 0xff) }
        withUnsafePointer(to: &from) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { _ = sendto(fd, reply, reply.count, 0, $0, length) }
        }
    }
}
