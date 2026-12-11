import Darwin
import Foundation

@testable import RemoteCore

/// The relay's TCP carrier in miniature, as `stream_bridge` in the relay does it: one connection
/// presents its token, then frames, and each frame goes on to a `TokenRelay` over UDP from a socket
/// of the bridge's own, with the token in front.
final class StreamTokenBridge: @unchecked Sendable {
    let port: UInt16
    private let listener: Int32
    private let relayPort: UInt16
    private let lock = NSLock()
    private var _carried = 0
    /// Frames the phone sent over TCP: more than zero proves the session took this route.
    var carried: Int { lock.withLock { _carried } }

    init(relayPort: UInt16) {
        self.relayPort = relayPort
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        var address = Self.loopback(port: 0)
        _ = withUnsafePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        listen(descriptor, 1)
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(descriptor, $0, &length) } }
        listener = descriptor
        port = UInt16(bigEndian: address.sin_port)
        Thread.detachNewThread { [self] in serveOne() }
    }

    func stop() { close(listener) }

    /// A UDP port that takes packets and never answers, which is how a network that blocks UDP looks from the phone.
    static func silentUDPPort() -> (descriptor: Int32, port: UInt16) {
        let descriptor = socket(AF_INET, SOCK_DGRAM, 0)
        var address = loopback(port: 0)
        _ = withUnsafePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(descriptor, $0, &length) } }
        return (descriptor, UInt16(bigEndian: address.sin_port))
    }

    private static func loopback(port: UInt16) -> sockaddr_in {
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        return address
    }

    private func serveOne() {
        let stream = accept(listener, nil, nil)
        guard stream >= 0, let token = Self.read(stream, count: 16) else { return }
        let udp = socket(AF_INET, SOCK_DGRAM, 0)
        var relay = Self.loopback(port: relayPort)
        _ = withUnsafePointer(to: &relay) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(udp, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        _ = token.withUnsafeBytes { send(udp, $0.baseAddress, token.count, 0) }
        Thread.detachNewThread { Self.carryDown(from: udp, to: stream) }
        while let header = Self.read(stream, count: 2) {
            let length = Int(header[0]) << 8 | Int(header[1])
            guard let payload = Self.read(stream, count: length) else { break }
            let datagram = token + payload
            _ = datagram.withUnsafeBytes { send(udp, $0.baseAddress, datagram.count, 0) }
            lock.withLock { _carried += 1 }
        }
        close(stream)
        close(udp)
    }

    private static func carryDown(from udp: Int32, to stream: Int32) {
        var buffer = [UInt8](repeating: 0, count: 65_536)
        while true {
            let read = recv(udp, &buffer, buffer.count, 0)
            guard read > 0 else { return }
            let frame = RelayStreamFrames.frame(Data(buffer[0..<read]))
            let written = frame.withUnsafeBytes { send(stream, $0.baseAddress, frame.count, 0) }
            guard written == frame.count else { return }
        }
    }

    private static func read(_ descriptor: Int32, count: Int) -> Data? {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: max(count, 1))
        while data.count < count {
            let read = recv(descriptor, &buffer, count - data.count, 0)
            guard read > 0 else { return nil }
            data.append(contentsOf: buffer[0..<read])
        }
        return data
    }
}
