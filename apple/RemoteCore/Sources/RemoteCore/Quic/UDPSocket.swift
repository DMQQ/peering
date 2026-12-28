import Darwin
import Foundation

/// One bound UDP socket: opening it, reading what arrived a burst at a time, sending, and closing it. ``QuicEndpoint`` has one; ``QuicListener`` has one for its port and one for each relay port.
///
/// `@unchecked Sendable`: `source` and `isClosed` are touched only on `queue`, and nothing else changes.
final class UDPSocket: @unchecked Sendable {
    let descriptor: Int32
    let local: QuicAddress
    private let queue: DispatchQueue
    private let reportsDestination: Bool
    private var source: DispatchSourceRead?
    private var isClosed = false

    /// - Parameter reportsDestination: whether each packet comes with the address it was sent to, which costs an allocation a packet: for a socket whose replies must leave from that address.
    init(port: UInt16, reportsDestination: Bool = false, queue: DispatchQueue) throws {
        (descriptor, local) = try Self.openDescriptor(port: port)
        self.queue = queue
        self.reportsDestination = reportsDestination
        if reportsDestination { PacketInfo.enable(on: descriptor) }
    }

    deinit { close() }

    /// Calls `onReadable` on `queue` whenever packets are waiting, for it to take them with ``receiveBurst(_:)``. Call once, on `queue`.
    func startReading(_ onReadable: @escaping () -> Void) {
        guard !isClosed, source == nil else { return }
        let source = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: queue)
        source.setEventHandler(handler: onReadable)
        source.setCancelHandler { [descriptor] in Darwin.close(descriptor) }
        self.source = source
        source.resume()
    }

    /// Hands over every waiting packet, and ends when there is none, on an error, or once `take` has closed the socket. Call on `queue`.
    func receiveBurst(_ take: (_ packet: Data, _ from: QuicAddress, _ to: in6_addr?) -> Void) {
        var buffer = [UInt8](repeating: 0, count: 2048)
        while !isClosed, let received = receive(into: &buffer) {
            take(Data(buffer[0..<received.count]), received.from, received.to)
        }
    }

    private func receive(into buffer: inout [UInt8]) -> PacketInfo.Received? {
        if reportsDestination { return PacketInfo.receive(descriptor, into: &buffer) }
        var storage = sockaddr_storage()
        var length = socklen_t(MemoryLayout<sockaddr_storage>.size)
        let read = withUnsafeMutablePointer(to: &storage) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { recvfrom(descriptor, &buffer, buffer.count, MSG_DONTWAIT, $0, &length) }
        }
        guard read > 0 else { return nil }
        return PacketInfo.Received(count: read, from: QuicAddress(storage: storage, length: length), to: nil)
    }

    /// From `source` when given and still this device's; otherwise the kernel picks. False when the packet did not leave, which its owner treats as one lost on the way. Call on `queue`.
    @discardableResult
    func send(_ bytes: Data, to destination: QuicAddress, from source: in6_addr? = nil) -> Bool {
        // The number may already belong to another file: a paced packet or a relay bind can come due after the close.
        guard !isClosed else { return false }
        if let source, PacketInfo.send(bytes, to: destination, from: source, through: descriptor) { return true }
        return bytes.withUnsafeBytes { buffer in
            destination.withSockaddr { pointer, length in
                sendto(descriptor, buffer.baseAddress, buffer.count, 0, pointer, length) >= 0
            }
        }
    }

    /// Call on `queue`. Nothing is read or sent afterwards.
    func close() {
        guard !isClosed else { return }
        isClosed = true
        guard let source else {
            Darwin.close(descriptor)
            return
        }
        // libdispatch aborts on a descriptor closed under a live source, so the cancel handler closes it.
        source.cancel()
        self.source = nil
    }

    /// Dual-stack, so one socket reaches IPv4 peers by their v4-mapped addresses. Left blocking: a full send queue makes the sender wait instead of losing the packet, and reads ask not to wait one by one.
    static func openDescriptor(port: UInt16) throws -> (Int32, QuicAddress) {
        let descriptor = socket(AF_INET6, SOCK_DGRAM, IPPROTO_UDP)
        guard descriptor >= 0 else { throw QuicEndpoint.Failure.socket(errno) }
        var no: Int32 = 0
        setsockopt(descriptor, IPPROTO_IPV6, IPV6_V6ONLY, &no, socklen_t(MemoryLayout<Int32>.size))
        var address = sockaddr_in6()
        address.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
        address.sin6_family = sa_family_t(AF_INET6)
        address.sin6_port = port.bigEndian
        address.sin6_addr = in6addr_any
        let bound = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in6>.size)) }
        }
        guard bound == 0 else {
            let code = errno
            Darwin.close(descriptor)
            throw QuicEndpoint.Failure.socket(code)
        }
        var storage = sockaddr_storage()
        var length = socklen_t(MemoryLayout<sockaddr_storage>.size)
        _ = withUnsafeMutablePointer(to: &storage) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(descriptor, $0, &length) }
        }
        return (descriptor, QuicAddress(storage: storage, length: length))
    }
}
