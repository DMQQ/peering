import Darwin
import Foundation

@testable import RemoteCore

/// A relay on loopback for one phone and one Mac that knows nothing of relays: the phone's packets arrive with its token in front, which is stripped before they go on to the Mac, and the Mac's answers go back to wherever the phone last spoke from. A bare token is the phone binding its route and is not forwarded.
final class FakeRelay: @unchecked Sendable {
    static let tokenLength = 16
    let phoneToken = Data(repeating: 0xA1, count: tokenLength)
    let macToken = Data(repeating: 0xB2, count: tokenLength)

    private let socket: Int32
    private let macPort: UInt16
    private let source: DispatchSourceRead
    /// Guards every property below.
    private let lock = NSLock()
    private var phone: sockaddr_in?
    private var toMac = 0
    private var toPhone = 0
    private var binds = 0
    private var forwarding: Bool

    let port: UInt16

    init(forwardingTo macPort: UInt16, forwards: Bool = true) throws {
        self.macPort = macPort
        forwarding = forwards
        let fd = Darwin.socket(AF_INET, SOCK_DGRAM, 0)
        guard fd >= 0 else { throw TestSetupError("no UDP socket for the fake relay") }
        var address = Self.loopback(port: 0)
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard bound == 0 else { close(fd); throw TestSetupError("the fake relay could not bind") }
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { _ = getsockname(fd, $0, &length) }
        }
        port = UInt16(bigEndian: address.sin_port)
        socket = fd
        source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: DispatchQueue(label: "test.fake-relay"))
        source.setEventHandler { [weak self] in self?.readAll() }
        source.setCancelHandler { close(fd) }
        source.resume()
    }

    deinit { source.cancel() }

    var session: RelaySession {
        RelaySession(
            controlHost: "127.0.0.1", controlPort: port, videoHost: "127.0.0.1", videoPort: port,
            controlToken: phoneToken, videoToken: phoneToken, remainingSeconds: 1_234
        )
    }

    var packetsToMac: Int { lock.withLock { toMac } }
    var packetsToPhone: Int { lock.withLock { toPhone } }
    var routeBinds: Int { lock.withLock { binds } }

    private func readAll() {
        var buffer = [UInt8](repeating: 0, count: 65_536)
        while true {
            var from = sockaddr_in()
            var length = socklen_t(MemoryLayout<sockaddr_in>.size)
            let count = withUnsafeMutablePointer(to: &from) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { recvfrom(socket, &buffer, buffer.count, MSG_DONTWAIT, $0, &length) }
            }
            guard count > 0 else { return }
            handle(Array(buffer[0..<count]), from: from)
        }
    }

    private func handle(_ bytes: [UInt8], from: sockaddr_in) {
        let fromMac = UInt16(bigEndian: from.sin_port) == macPort
        let destination: sockaddr_in? = lock.withLock {
            guard forwarding else { return nil }
            if fromMac {
                guard let phone else { return nil }
                toPhone += 1
                return phone
            }
            phone = from
            guard bytes.count > Self.tokenLength else { binds += 1; return nil }
            toMac += 1
            return Self.loopback(port: macPort)
        }
        guard var destination else { return }
        let payload = fromMac ? bytes : Array(bytes.dropFirst(Self.tokenLength))
        _ = withUnsafePointer(to: &destination) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                sendto(socket, payload, payload.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
    }

    private static func loopback(port: UInt16) -> sockaddr_in {
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
        return address
    }
}

/// A relay's signalling that has never heard where the Mac is, so the mover stays on the relay instead of trying a direct path.
final class PeerUnknownLink: RelayPeerLink, @unchecked Sendable {
    func send(_ message: RelayClientMessage) async throws {}
    func receive() async throws -> RelayServerMessage { .error(code: "peerAddressUnknown", message: "") }
    func cancel() {}
}

/// Routes that hand out the fake relay, counting how often one was asked for. Guards `asks` with `lock`.
final class FakeRelayRoutes: @unchecked Sendable {
    private let lock = NSLock()
    private var asks = 0
    var requests: Int { lock.withLock { asks } }

    func routes(_ answer: @escaping @Sendable () throws -> RelaySession) -> RelayRoutes {
        RelayRoutes(
            requestSession: { [self] _, _, _, _ in
                lock.withLock { asks += 1 }
                return try answer()
            },
            peerLookup: { RelayPeerLookup(open: { PeerUnknownLink() }) }
        )
    }
}
