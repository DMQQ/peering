import Darwin
import Foundation
import Testing

@testable import RemoteCore

@Suite("Replies leave from the address the peer sent to")
struct PacketInfoTests {
    private func openSocket(receivingInfo: Bool) throws -> (fd: Int32, port: UInt16) {
        let (fd, local) = try UDPSocket.openDescriptor(port: 0)
        if receivingInfo { PacketInfo.enable(on: fd) }
        var wait = timeval(tv_sec: 2, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size))
        return (fd, local.port)
    }

    private func address(_ text: String) -> in6_addr {
        var address = in6_addr()
        _ = inet_pton(AF_INET6, text, &address)
        return address
    }

    private func text(_ address: in6_addr) -> String {
        var copy = address
        var buffer = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
        inet_ntop(AF_INET6, &copy, &buffer, socklen_t(buffer.count))
        return String(cString: buffer)
    }

    /// Blocking: the sockets carry a receive timeout, so a lost packet fails the test instead of hanging it.
    private func receive(on fd: Int32) -> PacketInfo.Received? {
        var buffer = [UInt8](repeating: 0, count: 64)
        var flags = fcntl(fd, F_GETFL)
        flags &= ~O_NONBLOCK
        _ = fcntl(fd, F_SETFL, flags)
        var ready = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        guard poll(&ready, 1, 2000) > 0 else { return nil }
        return PacketInfo.receive(fd, into: &buffer)
    }

    @Test("a packet to ::1 says it arrived at ::1")
    func reportsTheDestination() throws {
        let server = try openSocket(receivingInfo: true)
        let client = try openSocket(receivingInfo: false)
        defer { close(server.fd); close(client.fd) }
        let target = try #require(QuicAddress(host: "::1", port: server.port))
        PacketInfoTestsSupport.plainSend(Data([1, 2, 3]), to: target, through: client.fd)
        let received = try #require(receive(on: server.fd))
        #expect(received.count == 3)
        #expect(received.from.port == client.port)
        #expect(received.to.map(text) == "::1")
    }

    @Test("a reply sent from the address asked arrives from that address")
    func sendsFromTheChosenAddress() throws {
        let server = try openSocket(receivingInfo: false)
        let client = try openSocket(receivingInfo: true)
        defer { close(server.fd); close(client.fd) }
        let target = try #require(QuicAddress(host: "::1", port: client.port))
        #expect(PacketInfo.send(Data([9]), to: target, from: address("::1"), through: server.fd))
        let received = try #require(receive(on: client.fd))
        #expect(received.from.hostText == "::1")
        #expect(received.from.port == server.port)
    }

    @Test("an address this machine does not have is refused, so the caller can send without it")
    func refusesAForeignSource() throws {
        let server = try openSocket(receivingInfo: false)
        defer { close(server.fd) }
        let target = try #require(QuicAddress(host: "::1", port: 9))
        #expect(!PacketInfo.send(Data([9]), to: target, from: address("2001:db8::77"), through: server.fd))
    }

    @Test("an IPv4 packet on the dual-stack socket arrives, with no IPv6 source to answer from")
    func ipv4HasNoSource() throws {
        let server = try openSocket(receivingInfo: true)
        let client = try openSocket(receivingInfo: false)
        defer { close(server.fd); close(client.fd) }
        let target = try #require(QuicAddress(host: "127.0.0.1", port: server.port))
        PacketInfoTestsSupport.plainSend(Data([4]), to: target, through: client.fd)
        let received = try #require(receive(on: server.fd))
        #expect(received.count == 1)
        #expect(received.to == nil)
    }

    @Test("v4-mapped, link-local and unspecified addresses are left to the kernel")
    func unusableSources() {
        #expect(!PacketInfo.isUsableSource(address("::ffff:192.0.2.1")))
        #expect(!PacketInfo.isUsableSource(address("fe80::1")))
        #expect(!PacketInfo.isUsableSource(address("::")))
        #expect(PacketInfo.isUsableSource(address("2001:db8::1")))
        #expect(PacketInfo.isUsableSource(address("::1")))
    }

    @Test("a control buffer that is truncated or lies about its length gives no address")
    func malformedControl() {
        #expect(PacketInfo.destination(in: ArraySlice([UInt8](repeating: 0, count: 8))) == nil)
        var lying = [UInt8](repeating: 0, count: 32)
        lying[0] = 200
        #expect(PacketInfo.destination(in: ArraySlice(lying)) == nil)
    }
}

private enum PacketInfoTestsSupport {
    static func plainSend(_ bytes: Data, to destination: QuicAddress, through fd: Int32) {
        bytes.withUnsafeBytes { buffer in
            destination.withSockaddr { pointer, length in
                _ = sendto(fd, buffer.baseAddress, buffer.count, 0, pointer, length)
            }
        }
    }
}
