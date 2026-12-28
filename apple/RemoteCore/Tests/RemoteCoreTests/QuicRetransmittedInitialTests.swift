import Darwin
import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("A client repeating its first Initial reaches the connection it opened")
    struct QuicRetransmittedInitialTests {
        @Test("the same Initial sent twice opens one connection and one link")
        func aRepeatedInitialOpensOneConnection() async throws {
            try await withTestEnds { client, mac in
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                defer { listener.cancel() }
                let links = Counter()
                listener.onLink = { _, _ in links.add() }
                let phone = try RawPhone(peer: QuicAddress(host: "127.0.0.1", port: listener.localPort)!, configuration: QuicConfiguration(identity: client))
                defer { phone.close() }

                let initial = phone.connection.outgoing()
                #expect(initial.count == 1)
                for _ in 0..<2 { phone.send(initial[0].bytes) }
                #expect(phone.waitUntilListenerHasRead())

                #expect(listener.halfOpenCount == 1)
                #expect(links.value == 1)
            }
        }

        @Test("a handshake completes on the one connection after its Initial was sent twice")
        func theHandshakeCompletesAfterARepeatedInitial() async throws {
            try await withTestEnds { client, mac in
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                defer { listener.cancel() }
                let links = Counter()
                listener.onLink = { _, _ in links.add() }
                let phone = try RawPhone(peer: QuicAddress(host: "127.0.0.1", port: listener.localPort)!, configuration: QuicConfiguration(identity: client))
                defer { phone.close() }

                phone.sendFirstFlightTwice()
                #expect(phone.completeHandshake())
                #expect(links.value == 1)
                #expect(listener.queue.sync { listener.entries.count } == 1)
            }
        }

        @Test("a handshake completes though the phone's first flight was lost")
        func theHandshakeOutlivesALostFirstFlight() async throws {
            try await withTestEnds { client, mac in
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                defer { listener.cancel() }
                let phone = try RawPhone(peer: QuicAddress(host: "127.0.0.1", port: listener.localPort)!, configuration: QuicConfiguration(identity: client))
                defer { phone.close() }

                #expect(phone.connection.outgoing().count == 1)
                #expect(phone.completeHandshake())
            }
        }

        @Test("a relay port stays open and owned by the one connection past the handshake deadline")
        func aRelayPortOutlivesTheHandshakeDeadline() async throws {
            try await withTestEnds { client, mac in
                let relay = try TokenRelay()
                defer { relay.stop() }
                let relayAddress = QuicAddress(host: "127.0.0.1", port: relay.port)!
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                defer { listener.cancel() }
                try listener.attachRelay(.init(address: relayAddress, token: TokenRelay.token(1)))
                let phone = try RawPhone(peer: relayAddress, configuration: QuicConfiguration(identity: client), relayToken: TokenRelay.token(0))
                defer { phone.close() }

                // The listener's port binds asynchronously, so the first flight is repeated until a reply shows it was heard.
                #expect(phone.sendFirstFlightTwiceUntilAnswered())
                #expect(phone.completeHandshake())
                #expect(listener.queue.sync { listener.entries.count } == 1)
                // The phone is established a moment before the Mac reads its last flight; tending earlier would sweep a connection that is only slow.
                for _ in 0..<500 where listener.halfOpenCount > 0 { try await Task.sleep(for: .milliseconds(10)) }
                #expect(listener.halfOpenCount == 0)

                listener.tend(at: .now + QuicListener.handshakeDeadline + .seconds(1))
                let (ports, owners, entries) = listener.queue.sync { (listener.ports.count, listener.ports.values.compactMap(\.owner), Array(listener.entries.keys)) }
                #expect(ports == 1)
                #expect(owners == entries)
            }
        }
    }
}

/// A phone driven by hand, so its first Initial can be sent twice as a client does when the Mac's first flight is lost or slow.
private final class RawPhone {
    let connection: QuicConnection
    private let fd: Int32
    private let local: QuicAddress
    private let peer: QuicAddress
    private let relayToken: Data

    init(peer: QuicAddress, configuration: QuicConfiguration, relayToken: Data = Data()) throws {
        let (fd, local) = try UDPSocket.openDescriptor(port: 0)
        self.fd = fd
        self.local = local
        self.peer = peer
        self.relayToken = relayToken
        connection = try QuicConnection.connect(local: local, peer: peer, configuration: configuration)
    }

    func close() { Darwin.close(fd) }

    func send(_ bytes: Data) {
        let framed = relayToken + bytes
        framed.withUnsafeBytes { buffer in
            peer.withSockaddr { pointer, length in _ = sendto(fd, buffer.baseAddress, buffer.count, 0, pointer, length) }
        }
    }

    func sendFirstFlightTwice() {
        for packet in connection.outgoing() {
            send(packet.bytes)
            send(packet.bytes)
        }
    }

    private func receiveOne() -> Data? {
        var waiting = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        guard poll(&waiting, 1, 200) > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: 2048)
        return PacketInfo.receive(fd, into: &buffer).map { Data(buffer[0..<$0.count]) }
    }

    /// A probe sent after the Initials is answered only once the listener has read everything before it.
    func waitUntilListenerHasRead() -> Bool {
        let question = DirectProbe.request()
        send(question)
        for _ in 0..<25 {
            if let packet = receiveOne(), DirectProbe.reply(packet, answers: question) { return true }
        }
        return false
    }

    func sendFirstFlightTwiceUntilAnswered() -> Bool {
        let flight = connection.outgoing()
        for _ in 0..<25 {
            for packet in flight { send(packet.bytes); send(packet.bytes) }
            guard let reply = receiveOne() else { continue }
            _ = connection.receive(reply, from: peer, to: local)
            return true
        }
        return false
    }

    func completeHandshake() -> Bool {
        for _ in 0..<50 where !connection.isEstablished {
            for packet in connection.outgoing() { send(packet.bytes) }
            if let reply = receiveOne() {
                _ = connection.receive(reply, from: peer, to: local)
            } else {
                // Without its timer the phone never repeats a lost datagram, and one dropped on a loaded machine stalled the handshake for good. Does nothing before it is due.
                connection.onTimeout()
            }
        }
        for packet in connection.outgoing() { send(packet.bytes) }
        return connection.isEstablished
    }
}
