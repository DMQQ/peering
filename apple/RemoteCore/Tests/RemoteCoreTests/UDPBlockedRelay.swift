import Darwin
import Foundation

@testable import RemoteCore

/// A relay the Mac cannot reach over UDP: it ignores the Mac's datagrams and carries the Mac over TCP, while the phone uses UDP as usual.
final class UDPBlockedRelay: @unchecked Sendable {
    let udpPort: UInt16
    let tcpPort: UInt16
    let macToken = Data(repeating: 0xAA, count: 16)
    let phoneToken = Data(repeating: 0xBB, count: 16)
    private let udp: Int32
    private let listener: Int32
    private let lock = NSLock()
    private var phone: sockaddr_in?
    private var mac: Int32 = -1
    private var running = true
    private var _macTokens: [Data] = []
    var macTokens: [Data] { lock.withLock { _macTokens } }

    init() throws {
        udp = socket(AF_INET, SOCK_DGRAM, 0)
        listener = socket(AF_INET, SOCK_STREAM, 0)
        udpPort = try Self.bindLoopback(udp)
        tcpPort = try Self.bindLoopback(listener)
        guard Darwin.listen(listener, 1) == 0 else { throw TestSetupError("no TCP port for the relay") }
        var timeout = timeval(tv_sec: 0, tv_usec: 100_000)
        setsockopt(udp, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        Thread.detachNewThread { [self] in serveUDP() }
        Thread.detachNewThread { [self] in serveTCP() }
    }

    func stop() {
        lock.withLock { running = false }
        close(listener)
        let stream = lock.withLock { mac }
        if stream >= 0 { shutdown(stream, SHUT_RDWR) }
    }

    private static func bindLoopback(_ descriptor: Int32) throws -> UInt16 {
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let bound = withUnsafePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(descriptor, $0, length) } }
        guard bound == 0 else { throw TestSetupError("no port for the relay") }
        _ = withUnsafeMutablePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(descriptor, $0, &length) } }
        return UInt16(bigEndian: address.sin_port)
    }

    private func serveUDP() {
        var buffer = [UInt8](repeating: 0, count: 2048)
        while lock.withLock({ running }) {
            var from = sockaddr_in()
            var length = socklen_t(MemoryLayout<sockaddr_in>.size)
            let read = withUnsafeMutablePointer(to: &from) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { recvfrom(udp, &buffer, buffer.count, 0, $0, &length) } }
            guard read >= 16, Data(buffer[0..<16]) == phoneToken else { continue }
            let payload = Data(buffer[16..<read])
            let stream = lock.withLock { () -> Int32 in
                phone = from
                return mac
            }
            if payload == RelayStreamFrames.ping {
                sendToPhone(RelayStreamFrames.pong)
            } else if !payload.isEmpty, stream >= 0 {
                _ = [UInt8](RelayStreamFrames.frame(payload)).withUnsafeBytes { send(stream, $0.baseAddress, $0.count, 0) }
            }
        }
        close(udp)
    }

    private func serveTCP() {
        let stream = accept(listener, nil, nil)
        guard stream >= 0 else { return }
        defer { close(stream) }
        var token = [UInt8](repeating: 0, count: 16)
        guard recv(stream, &token, token.count, MSG_WAITALL) == token.count else { return }
        lock.withLock {
            _macTokens.append(Data(token))
            mac = stream
        }
        var decoder = RelayStreamFrames.Decoder()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let read = recv(stream, &buffer, buffer.count, 0)
            guard read > 0 else { break }
            for packet in decoder.append(Data(buffer[0..<read])) where !packet.isEmpty { sendToPhone(packet) }
        }
        lock.withLock { mac = -1 }
    }

    private func sendToPhone(_ packet: Data) {
        guard var destination = lock.withLock({ phone }) else { return }
        let bytes = [UInt8](packet)
        _ = withUnsafePointer(to: &destination) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sendto(udp, bytes, bytes.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
    }
}
