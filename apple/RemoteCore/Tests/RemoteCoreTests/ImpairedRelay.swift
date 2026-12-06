import Darwin
import Foundation

@testable import RemoteCore

/// What the path between the two ends does to packets, per direction. A bandwidth cap is a FIFO bottleneck with a router-sized buffer: past it packets are tail-dropped, which is where a standing queue (bufferbloat) shows.
struct LinkConditions: Sendable {
    var delay: Duration = .zero
    var jitter: Duration = .zero
    var loss = 0.0
    /// Chance a packet is held back an extra `reorderDelay`, so later ones overtake it.
    var reorder = 0.0
    var reorderDelay: Duration = .milliseconds(40)
    var bandwidthKbps: Int?
    var bufferDuration: Duration = .milliseconds(150)
    /// Everything is dropped while set.
    var blackout = false
}

/// ``TokenRelay``'s forwarding (16-byte token, first byte names the sender) with ``LinkConditions`` applied between receiving and forwarding.
/// `@unchecked Sendable`: every mutable property is guarded by `lock`.
final class ImpairedRelay: @unchecked Sendable {
    let port: UInt16
    var address: QuicAddress { QuicAddress(host: "127.0.0.1", port: port)! }

    private struct Pending {
        let due: ContinuousClock.Instant
        let bytes: [UInt8]
        let to: sockaddr_in
    }

    private let fd: Int32
    private let lock = NSLock()
    private var ends: [UInt8: sockaddr_in] = [:]
    private var pending: [Pending] = []
    private var conditions: [UInt8: LinkConditions] = [0: .init(), 1: .init()]
    private var linkFreeAt: [UInt8: ContinuousClock.Instant] = [:]
    private var random: UInt64
    private var running = true
    private var receiving = true
    private var _forwarded = 0
    private var _dropped = 0
    private var _bindings = Set<UInt16>()

    var forwarded: Int { lock.withLock { _forwarded } }
    var dropped: Int { lock.withLock { _dropped } }
    /// Distinct source ports the phone (side 0) has used.
    var phonePorts: Int { lock.withLock { _bindings.count } }

    init(seed: UInt64 = 0x5EED) throws {
        random = seed
        let descriptor = socket(AF_INET, SOCK_DGRAM, 0)
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        _ = withUnsafePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(descriptor, $0, &length) } }
        port = UInt16(bigEndian: address.sin_port)
        var timeout = timeval(tv_sec: 0, tv_usec: 20_000)
        setsockopt(descriptor, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        var buffer: Int32 = 4 << 20
        setsockopt(descriptor, SOL_SOCKET, SO_RCVBUF, &buffer, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(descriptor, SOL_SOCKET, SO_SNDBUF, &buffer, socklen_t(MemoryLayout<Int32>.size))
        fd = descriptor
        Thread.detachNewThread { [self] in receiveLoop() }
        Thread.detachNewThread { [self] in sendLoop() }
    }

    /// Both directions at once.
    func set(_ conditions: LinkConditions) { lock.withLock { self.conditions = [0: conditions, 1: conditions] } }
    /// Packets travelling from the phone (side 0) or from the Mac (side 1).
    func set(_ conditions: LinkConditions, from side: UInt8) { lock.withLock { self.conditions[side] = conditions } }
    func setBlackout(_ on: Bool) {
        lock.withLock { for side in [UInt8(0), 1] { conditions[side]?.blackout = on } }
    }

    /// The phone's NAT mapping changes: the relay's idea of where the phone is now points nowhere until the phone's next packet corrects it.
    func stalePhoneAddress() {
        lock.withLock { ends[0]?.sin_port = UInt16(9).bigEndian }
    }

    func stop() { lock.withLock { running = false } }

    private func nextRandom() -> Double {
        random &+= 0x9E37_79B9_7F4A_7C15
        var z = random
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((z ^ (z >> 31)) >> 11) / Double(1 << 53)
    }

    private func receiveLoop() {
        var buffer = [UInt8](repeating: 0, count: 2048)
        while lock.withLock({ running }) {
            var from = sockaddr_in()
            var length = socklen_t(MemoryLayout<sockaddr_in>.size)
            let read = withUnsafeMutablePointer(to: &from) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { recvfrom(fd, &buffer, buffer.count, 0, $0, &length) } }
            guard read >= 16 else { continue }
            let side = buffer[0]
            let now = ContinuousClock.now
            lock.withLock {
                ends[side] = from
                if side == 0 { _bindings.insert(from.sin_port) }
                guard read > 16, let to = ends[side == 0 ? 1 : 0], let rules = conditions[side] else { return }
                schedule(Array(buffer[16..<read]), to: to, from: side, rules: rules, now: now)
            }
        }
        lock.withLock { receiving = false }
    }

    /// Under `lock`.
    private func schedule(_ bytes: [UInt8], to: sockaddr_in, from side: UInt8, rules: LinkConditions, now: ContinuousClock.Instant) {
        if rules.blackout || nextRandom() < rules.loss {
            _dropped += 1
            return
        }
        var departs = now
        if let kbps = rules.bandwidthKbps {
            let start = max(now, linkFreeAt[side] ?? now)
            if start - now > rules.bufferDuration {
                _dropped += 1
                return
            }
            let serialisation = Duration.microseconds(Int64(bytes.count * 8 * 1000 / max(kbps, 1)))
            linkFreeAt[side] = start + serialisation
            departs = start + serialisation
        }
        var due = departs + rules.delay
        if rules.jitter > .zero { due += rules.jitter * nextRandom() }
        if rules.reorder > 0, nextRandom() < rules.reorder { due += rules.reorderDelay }
        pending.append(Pending(due: due, bytes: bytes, to: to))
    }

    private func sendLoop() {
        while lock.withLock({ running }) {
            let now = ContinuousClock.now
            let due = lock.withLock { () -> [Pending] in
                let ready = pending.filter { $0.due <= now }.sorted { $0.due < $1.due }
                pending.removeAll { $0.due <= now }
                return ready
            }
            for packet in due {
                var destination = packet.to
                _ = withUnsafePointer(to: &destination) { pointer in
                    pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sendto(fd, packet.bytes, packet.bytes.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
                }
            }
            if !due.isEmpty { lock.withLock { _forwarded += due.count } }
            usleep(300)
        }
        while lock.withLock({ receiving }) { usleep(1000) }
        close(fd)
    }
}
