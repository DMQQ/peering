import Darwin
import Foundation
import Testing

@testable import RemoteCore

@Suite("The UDP socket under every QUIC connection", .timeLimit(.minutes(1)))
struct UDPSocketTests {
    private let queue = DispatchQueue(label: "test.udp-socket")

    private func open(port: UInt16 = 0, reportsDestination: Bool = false) throws -> UDPSocket {
        try UDPSocket(port: port, reportsDestination: reportsDestination, queue: queue)
    }

    private func loopback(_ host: String, _ port: UInt16) throws -> QuicAddress {
        try #require(QuicAddress(host: host, port: port))
    }

    /// A lost packet fails the test here instead of hanging it.
    private func waitUntilReadable(_ socket: UDPSocket) -> Bool {
        var waiting = pollfd(fd: socket.descriptor, events: Int16(POLLIN), revents: 0)
        return poll(&waiting, 1, 2000) > 0
    }

    private func takeAll(from socket: UDPSocket) -> [Data] {
        queue.sync {
            var packets: [Data] = []
            socket.receiveBurst { packet, _, _ in packets.append(packet) }
            return packets
        }
    }

    /// The read source's cancel handler closes the descriptor a moment after the close is asked for.
    private func isFreed(_ port: UInt16) async -> Bool {
        let deadline = ContinuousClock.now + .seconds(5)
        while ContinuousClock.now < deadline {
            if let descriptor = try? UDPSocket.openDescriptor(port: port).0 {
                Darwin.close(descriptor)
                return true
            }
            await Task.yield()
        }
        return false
    }

    // MARK: - Opening

    @Test("a socket is reachable over IPv4 and IPv6 on the port it reports")
    func opensDualStack() throws {
        let socket = try open()
        let spy = try LoopbackSpy()
        defer { spy.close() }
        for host in ["127.0.0.1", "::1"] {
            spy.send(Data(host.utf8), to: try loopback(host, socket.local.port))
            #expect(waitUntilReadable(socket))
            #expect(takeAll(from: socket) == [Data(host.utf8)])
        }
    }

    @Test("a port already taken is refused with the kernel's reason")
    func aTakenPortIsRefused() throws {
        let holder = try open()
        #expect {
            _ = try open(port: holder.local.port)
        } throws: { error in
            guard case QuicEndpoint.Failure.socket(EADDRINUSE) = error else { return false }
            return true
        }
    }

    // MARK: - Reading

    @Test("one burst takes every packet there is, in order, including those that arrive during it")
    func aBurstEmptiesTheSocket() throws {
        let socket = try open()
        let spy = try LoopbackSpy()
        defer { spy.close() }
        let target = try loopback("127.0.0.1", socket.local.port)
        let packets = (0..<40).map { Data([UInt8($0)]) }
        spy.send(packets[0], to: target)
        #expect(waitUntilReadable(socket))

        queue.sync {
            var taken: [Data] = []
            socket.receiveBurst { packet, from, _ in
                taken.append(packet)
                #expect(from == spy.address)
                guard taken.count < packets.count else { return }
                spy.send(packets[taken.count], to: target)
                #expect(waitUntilReadable(socket))
            }
            #expect(taken == packets)
        }
        #expect(takeAll(from: socket).isEmpty, "an empty socket ends the burst instead of waiting for a packet")
    }

    @Test("the address a packet was sent to is reported only by a socket asked for it", arguments: [true, false])
    func destinationIsReportedOnRequest(_ reportsDestination: Bool) throws {
        let socket = try open(reportsDestination: reportsDestination)
        let spy = try LoopbackSpy()
        defer { spy.close() }
        spy.send(Data([1]), to: try loopback("::1", socket.local.port))
        #expect(waitUntilReadable(socket))
        queue.sync {
            var destinations: [in6_addr?] = []
            socket.receiveBurst { _, _, to in destinations.append(to) }
            #expect(destinations.count == 1)
            #expect(destinations.first.map { $0 != nil } == reportsDestination)
        }
    }

    @Test("an error the network left on the socket ends that burst and not the reading")
    func anErrorDoesNotStopTheReading() async throws {
        let socket = try open()
        let spy = try LoopbackSpy()
        defer { spy.close() }
        // Connected to a port nobody has, so the refusal comes back as an error on this socket.
        let nobody = try loopback("::1", 9)
        #expect(nobody.withSockaddr { connect(socket.descriptor, $0, $1) } == 0)
        #expect(Darwin.send(socket.descriptor, [0], 1, 0) == 1)
        #expect(waitUntilReadable(socket))
        #expect(disconnectx(socket.descriptor, sae_associd_t(SAE_ASSOCID_ANY), sae_connid_t(SAE_CONNID_ANY)) == 0)

        let (packets, arrivals) = AsyncStream.makeStream(of: Data.self)
        queue.sync {
            socket.startReading { [weak socket] in socket?.receiveBurst { packet, _, _ in arrivals.yield(packet) } }
        }
        spy.send(Data([7]), to: try loopback("::1", socket.local.port))
        #expect(await packets.first { _ in true } == Data([7]))
        queue.sync { socket.close() }
    }

    // MARK: - Sending

    @Test("a packet the kernel refuses is lost, and the next one still leaves")
    func aRefusedPacketIsOnlyLost() throws {
        let socket = try open()
        let spy = try LoopbackSpy()
        defer { spy.close() }
        queue.sync {
            #expect(!socket.send(Data(count: 70_000), to: spy.address), "larger than any datagram")
            #expect(socket.send(Data([5]), to: spy.address))
        }
        #expect(spy.receive()?.bytes == Data([5]))
    }

    /// UDP on loopback never fills the send queue, so what is checked is the mode that decides what happens when it does.
    @Test("a full send queue makes the sender wait instead of losing the packet")
    func sendsWait() throws {
        let socket = try open()
        #expect(fcntl(socket.descriptor, F_GETFL) & O_NONBLOCK == 0)
    }

    @Test("a packet meant to leave from an address this device no longer has leaves from another")
    func aLostSourceFallsBack() throws {
        let socket = try open()
        let spy = try LoopbackSpy()
        defer { spy.close() }
        var gone = in6_addr()
        #expect(inet_pton(AF_INET6, "2001:db8::77", &gone) == 1)
        let target = try loopback("::1", spy.address.port)
        queue.sync { _ = socket.send(Data([6]), to: target, from: gone) }
        #expect(spy.receive()?.bytes == Data([6]))
    }

    // MARK: - Closing

    /// The descriptor is still open here, because its cancel handler waits for this queue: reading or sending would work, which is what makes it a test. Later the number belongs to another file.
    @Test("a socket closed with a packet waiting neither reads it nor sends")
    func nothingTouchesTheDescriptorAfterTheClose() throws {
        let socket = try open()
        let spy = try LoopbackSpy()
        defer { spy.close() }
        let target = try loopback("127.0.0.1", socket.local.port)
        queue.sync {
            socket.startReading {}
            spy.send(Data([1]), to: target)
            #expect(waitUntilReadable(socket))
            socket.close()
            #expect(fcntl(socket.descriptor, F_GETFD) >= 0, "still open while this queue is busy")
            socket.receiveBurst { _, _, _ in Issue.record("read after the close") }
            #expect(!socket.send(Data([2]), to: spy.address))
        }
        #expect(spy.receive(timeoutMilliseconds: 150) == nil)
    }

    @Test("a packet whose handling closes the socket is the last one of its burst")
    func aCloseDuringABurstEndsIt() throws {
        let socket = try open()
        let spy = try LoopbackSpy()
        defer { spy.close() }
        let target = try loopback("127.0.0.1", socket.local.port)
        spy.send(Data([1]), to: target)
        #expect(waitUntilReadable(socket))
        queue.sync {
            socket.startReading {}
            var taken: [Data] = []
            socket.receiveBurst { packet, _, _ in
                taken.append(packet)
                guard taken.count == 1 else { return }
                spy.send(Data([2]), to: target)
                #expect(waitUntilReadable(socket))
                socket.close()
            }
            #expect(taken == [Data([1])])
        }
    }

    @Test("a socket never read from gives its port back at once, and closing twice is harmless")
    func anUnreadSocketClosesAtOnce() throws {
        let socket = try open()
        queue.sync {
            socket.close()
            socket.close()
        }
        let next = try open(port: socket.local.port)
        #expect(next.local.port == socket.local.port)
    }

    /// Opens, reads and lets go of a socket in a scope of its own, so nothing here still holds it when the port is tried.
    private func portOfASocketLetGo(closing: Bool) throws -> UInt16 {
        let socket = try open()
        queue.sync {
            socket.startReading {}
            if closing { socket.close() }
        }
        return socket.local.port
    }

    @Test("a socket being read gives its port back when closed, and when only let go of", arguments: [true, false])
    func aReadSocketGivesItsPortBack(_ closed: Bool) async throws {
        #expect(await isFreed(try portOfASocketLetGo(closing: closed)))
    }
}
