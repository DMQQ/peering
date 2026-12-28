import Darwin
import Foundation

@testable import RemoteCore

/// Shared by the loopback tests of the listener, its relay ports and the endpoint. Not private because several test files use it; the prefix keeps the names from meeting another file's helpers.

func loopbackEventually(seconds: Double = 5, _ condition: () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(seconds)
    while Date() < deadline {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return condition()
}

/// `127.0.0.1` and the port `descriptor` is bound to, which is how a test sends to a socket a listener opened.
func loopbackAddress(ofSocket descriptor: Int32) -> QuicAddress? {
    var storage = sockaddr_storage()
    var length = socklen_t(MemoryLayout<sockaddr_storage>.size)
    let named = withUnsafeMutablePointer(to: &storage) { pointer in
        pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(descriptor, $0, &length) == 0 }
    }
    guard named else { return nil }
    return QuicAddress(host: "127.0.0.1", port: QuicAddress(storage: storage, length: length).port)
}

extension QuicListener {
    var portDescriptors: Set<Int32> { queue.sync { Set(ports.keys) } }
}

/// A UDP socket the test owns: a stand-in for a relay or a peer, seeing exactly the bytes sent to it and the socket they came from.
final class LoopbackSpy {
    let address: QuicAddress
    private let descriptor: Int32

    init() throws {
        let (descriptor, local) = try UDPSocket.openDescriptor(port: 0)
        self.descriptor = descriptor
        guard let address = QuicAddress(host: "127.0.0.1", port: local.port) else { throw TestSetupError("no loopback address") }
        self.address = address
    }

    func close() { Darwin.close(descriptor) }

    func send(_ bytes: Data, to destination: QuicAddress) {
        bytes.withUnsafeBytes { buffer in
            destination.withSockaddr { pointer, length in _ = sendto(descriptor, buffer.baseAddress, buffer.count, 0, pointer, length) }
        }
    }

    func receive(timeoutMilliseconds: Int32 = 2000) -> (bytes: Data, from: QuicAddress)? {
        var waiting = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
        guard poll(&waiting, 1, timeoutMilliseconds) > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: 2048)
        guard let received = PacketInfo.receive(descriptor, into: &buffer) else { return nil }
        return (Data(buffer[0..<received.count]), received.from)
    }

    /// Whatever arrives next that is not a handshake reply the listener sent on its own.
    func receive(matching accept: (Data) -> Bool, timeoutMilliseconds: Int32 = 2000) -> (bytes: Data, from: QuicAddress)? {
        while let packet = receive(timeoutMilliseconds: timeoutMilliseconds) {
            if accept(packet.bytes) { return packet }
        }
        return nil
    }

    /// A question answered only once the listener has read every packet sent to it before the question: the way to know a refusal or an acceptance has happened.
    func waitUntilRead(by peer: QuicAddress) -> Bool {
        let question = DirectProbe.request()
        send(question, to: peer)
        return receive(matching: { DirectProbe.reply($0, answers: question) }, timeoutMilliseconds: 3000) != nil
    }
}

/// Opens connections the way a flood of strangers would: each a fresh handshake's first packets, never answered.
final class LoopbackInitialSender {
    private let spy: LoopbackSpy
    private let local: QuicAddress
    private let configuration: QuicConfiguration

    init(configuration: QuicConfiguration) throws {
        self.configuration = configuration
        spy = try LoopbackSpy()
        local = spy.address
    }

    func sendInitial(to peer: QuicAddress) throws {
        let dialer = try QuicConnection.connect(local: local, peer: peer, configuration: configuration)
        for packet in dialer.outgoing() { spy.send(packet.bytes, to: peer) }
    }

    /// A first packet that parses as an Initial for a fresh connection but is too short to be one, as a stranger's junk would be.
    func sendTruncatedInitial(to peer: QuicAddress) throws {
        let dialer = try QuicConnection.connect(local: local, peer: peer, configuration: configuration)
        for packet in dialer.outgoing() { spy.send(packet.bytes.prefix(120), to: peer) }
    }

    func waitUntilRead(by peer: QuicAddress) -> Bool { spy.waitUntilRead(by: peer) }

    func close() { spy.close() }
}
