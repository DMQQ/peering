import Darwin
import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("A datagram quiche cannot read is not hearing the peer")
    struct QuicJunkPacketTests {
        private static func forgedShortHeader(carrying id: Data) -> Data {
            Data([0x40]) + id + Data(repeating: 0x5a, count: 40)
        }

        @Test("quiche's three answers to a packet on an established pair")
        func receiptsOnAnEstablishedPair() async throws {
            try await withTestEnds { client, mac in
                let network = try SimulatedNetwork(phone: QuicConfiguration(identity: client), mac: QuicConfiguration(identity: mac))
                try network.establish()
                let macConnection = try #require(network.mac).connection
                let phoneConnection = network.phone.connection
                let phoneAddress = network.phoneAddress
                let macAddress = network.relayAddress
                let local = network.directAddress

                #expect(phoneConnection.receive(Data([0]), from: macAddress, to: phoneAddress) == .unread)
                let forgedForPhone = Self.forgedShortHeader(carrying: try #require(phoneConnection.sourceIDs.first))
                #expect(phoneConnection.receive(forgedForPhone, from: macAddress, to: phoneAddress) == .unread)
                let forgedForMac = Self.forgedShortHeader(carrying: try #require(macConnection.sourceIDs.first))
                #expect(macConnection.receive(forgedForMac, from: phoneAddress, to: local) == .unread)

                network.phone.send(Frame(kind: .command, payload: Data("real".utf8)))
                network.phone.writeUnsent()
                let real = try #require(phoneConnection.outgoing().first)
                #expect(macConnection.receive(real.bytes, from: phoneAddress, to: real.destination) == .taken)
            }
        }

        @Test("junk as a connection's very first packet is refused")
        func junkFirstPacketIsRefused() async throws {
            try await withTestEnds { _, mac in
                let local = QuicAddress.fixture("198.51.100.7:51517")
                let peer = QuicAddress.fixture("10.0.0.2:40000")
                let fresh = try QuicConnection.accept(local: local, peer: peer, configuration: QuicConfiguration(identity: mac))
                #expect(fresh.receive(Data([0]), from: peer, to: local) == .refused)
            }
        }

        @Test("a forged packet with a real id from another address teaches the listener nothing")
        func forgeryDoesNotRedirectReplies() async throws {
            try await withTestEnds { client, mac in
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                defer { listener.cancel() }
                let phone = try QuicFrameLink.dial(QuicAddress(host: "127.0.0.1", port: listener.localPort)!, relay: nil, configuration: QuicConfiguration(identity: client), label: "test.phone")
                defer { phone.close() }
                let forger = try Forger(target: QuicAddress(host: "127.0.0.1", port: listener.localPort)!)
                defer { forger.close() }

                let idle = await Arrivals().wait(seconds: 5) { _ in
                    listener.queue.sync { listener.entries.values.first?.lastHeard.map { .now - $0 > .milliseconds(150) } } == true
                }
                #expect(idle, "the handshake settled")
                let before = listener.queue.sync { listener.entries.values.first.map { ($0.lastHeard, Set($0.replyVia.keys), Set($0.replyFrom.keys), $0.connection.sourceIDs) } }
                let known = try #require(before)

                forger.send(Self.forgedShortHeader(carrying: try #require(known.3.first)))
                #expect(forger.waitUntilListenerHasRead())

                let after = listener.queue.sync { listener.entries.values.first.map { ($0.lastHeard, Set($0.replyVia.keys), Set($0.replyFrom.keys)) } }
                #expect(after?.0 == known.0, "an unread packet did not stamp the connection as heard")
                #expect(after?.1 == known.1)
                #expect(after?.2 == known.2, "and no reply address was learned for the forger")
            }
        }

        @Test("a one byte knock from a stranger does not stamp the phone endpoint as having heard anyone")
        func knockDoesNotResetSilence() async throws {
            try await withTestEnds { client, mac in
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                defer { listener.cancel() }
                let link = try QuicFrameLink.dial(QuicAddress(host: "127.0.0.1", port: listener.localPort)!, relay: nil, configuration: QuicConfiguration(identity: client), label: "test.phone")
                defer { link.close() }
                let endpoint = try #require(link.endpoint)

                let idle = await Arrivals().wait(seconds: 5) { _ in
                    endpoint.queue.sync { endpoint.silence.map { $0 > .milliseconds(150) } } == true
                }
                #expect(idle, "the handshake settled")
                let stranger = QuicAddress.fixture("192.0.2.77:4000")
                let (before, after) = endpoint.queue.sync { () -> (Duration?, Duration?) in
                    let before = endpoint.silence
                    _ = endpoint.receivePacket(Data([0]), from: stranger)
                    return (before, endpoint.silence)
                }
                let heardBefore = try #require(before)
                let heardAfter = try #require(after)
                #expect(heardAfter >= heardBefore)
                #expect(endpoint.queue.sync { endpoint.elsewhereSilence } ?? .zero >= heardBefore, "nor was the stranger's address counted")
            }
        }
    }
}

/// A socket that is not the phone's, sending to the listener.
private final class Forger {
    private let fd: Int32
    private let target: QuicAddress

    init(target: QuicAddress) throws {
        (fd, _) = try UDPSocket.openDescriptor(port: 0)
        self.target = target
    }

    func close() { Darwin.close(fd) }

    func send(_ bytes: Data) {
        bytes.withUnsafeBytes { buffer in
            target.withSockaddr { pointer, length in _ = sendto(fd, buffer.baseAddress, buffer.count, 0, pointer, length) }
        }
    }

    /// A probe sent after the forgery is answered only once the listener has read everything before it.
    func waitUntilListenerHasRead() -> Bool {
        let question = DirectProbe.request()
        send(question)
        for _ in 0..<25 {
            var waiting = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            guard poll(&waiting, 1, 200) > 0 else { continue }
            var buffer = [UInt8](repeating: 0, count: 2048)
            if let received = PacketInfo.receive(fd, into: &buffer), DirectProbe.reply(Data(buffer[0..<received.count]), answers: question) { return true }
        }
        return false
    }
}
