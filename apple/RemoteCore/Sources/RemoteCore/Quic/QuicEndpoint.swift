import Darwin
import Foundation
import os

private let quicLog = Logger(subsystem: "pl.dmq.peering", category: "quic")

/// A UDP socket that drives one QUIC connection: it reads packets into it, writes what it produces, and runs its timer.
///
/// The phone dials with ``connect(to:configuration:queue:relay:)``; the Mac waits with ``listen(port:configuration:queue:relay:)`` and serves the first peer that arrives. Neither moves a packet until ``start(_:)``. `@unchecked Sendable`: all mutable state is touched only on `queue`.
public final class QuicEndpoint: @unchecked Sendable {
    public let queue: DispatchQueue
    private let fd: Int32
    private let configuration: QuicConfiguration
    private let local: QuicAddress
    private var source: DispatchSourceRead?
    private var timer: DispatchSourceTimer?
    private var connection: QuicConnection?
    var closed = false
    var relay: RelayRoute?
    /// Set once the relay is found unreachable over UDP: packets to it go over TCP from then on.
    var relayStream: RelayStreamCarrier?
    var relayAnswered = false

    /// The relay's UDP port and this end's token: the relay forwards a datagram by the token in front of it and strips it, so the token goes on every packet sent there and never arrives on one.
    public struct RelayRoute: Sendable {
        public let address: QuicAddress
        public let token: Data
        /// Where to carry the packets if UDP to `address` turns out to be blocked; `nil` keeps UDP.
        public let stream: StreamRoute?

        public init(address: QuicAddress, token: Data, stream: StreamRoute? = nil) {
            self.address = address
            self.token = token
            self.stream = stream
        }
    }

    /// Set by ``start(_:)``, on `queue`.
    private var events = Events()
    private var reportedClosed = false
    private var lastHeard: ContinuousClock.Instant?
    /// Answered addresses, a set so a flood of answers between two looks holds one entry each.
    private var probeReplies: Set<QuicAddress> = []
    /// The last few questions per address and when each left: one is sent every quarter second and a relay-length round trip answers an earlier one.
    private var probeQuestions: [QuicAddress: [(question: Data, askedAt: ContinuousClock.Instant)]] = [:]
    /// How long the last answer from each address took.
    private var probeRoundTrips: [QuicAddress: Duration] = [:]
    /// When quiche last took a packet, on the session's clock. Under a lock of its own, because the session's silence watchdog reads it off `queue`.
    private let heardAt = OSAllocatedUnfairLock<TimeInterval?>(initialState: nil)
    private var lastHeardFromRelay: ContinuousClock.Instant?
    private var lastHeardFromElsewhere: ContinuousClock.Instant?
    /// Every address but the relay's that a counted packet came from, each logged once: the sign a direct path's packets get through. Trap: logged on every change of the last one, two addresses that alternate wrote a line a packet.
    private var strangers: Set<QuicAddress> = []
    // Weak: a packet the pacer holds can come due after the endpoint is released, and `unowned` crashed a test run there.
    private lazy var pacer = QuicPacer(queue: queue) { [weak self] packet in self?.send(packet) }

    public enum Failure: Error {
        case socket(Int32)
    }

    private init(fd: Int32, local: QuicAddress, configuration: QuicConfiguration, queue: DispatchQueue, relay: RelayRoute?, dialled: QuicConnection?) {
        self.fd = fd
        self.local = local
        self.configuration = configuration
        self.queue = queue
        self.relay = relay
        connection = dialled
    }

    /// Dials `peer`, which is the relay's address when `relay` is given. The first packet leaves at ``start(_:)``.
    public static func connect(to peer: QuicAddress, configuration: QuicConfiguration, queue: DispatchQueue, relay: RelayRoute? = nil) throws -> QuicEndpoint {
        let (fd, local) = try openSocket(port: 0)
        let connection = try QuicConnection.connect(local: local, peer: peer, configuration: configuration)
        return QuicEndpoint(fd: fd, local: local, configuration: configuration, queue: queue, relay: relay, dialled: connection)
    }

    /// Waits for a peer on `port`, or behind the relay when `relay` is given, once ``start(_:)`` is called.
    public static func listen(port: UInt16, configuration: QuicConfiguration, queue: DispatchQueue, relay: RelayRoute? = nil) throws -> QuicEndpoint {
        let (fd, local) = try openSocket(port: port)
        return QuicEndpoint(fd: fd, local: local, configuration: configuration, queue: queue, relay: relay, dialled: nil)
    }

    /// Begins reading, and for a dialled endpoint sends its first packet. Call once.
    public func start(_ events: Events) {
        queue.async { [self] in
            // Cancelled before it started: the read source is what closes the socket, and there is none yet.
            guard !closed else {
                Darwin.close(fd)
                return
            }
            self.events = events
            startReading()
            bindRelay()
            guard connection != nil else { return }
            probeRelayReachability()
            flush()
        }
    }

    /// The token alone tells the relay where this end is, so the peer's first packet has somewhere to go.
    func bindRelay() {
        guard let relay else { return }
        if let relayStream { relayStream.send(Data()) } else { write(relay.token, to: relay.address) }
    }

    private func send(_ packet: QuicConnection.Packet) {
        guard !closed else { return }
        if let relay, packet.destination == relay.address {
            if let relayStream { relayStream.send(packet.bytes) } else { write(relay.token + packet.bytes, to: packet.destination) }
        } else {
            write(packet.bytes, to: packet.destination)
        }
    }

    func write(_ bytes: Data, to destination: QuicAddress) {
        bytes.withUnsafeBytes { buffer in
            destination.withSockaddr { pointer, length in
                _ = sendto(fd, buffer.baseAddress, buffer.count, 0, pointer, length)
            }
        }
    }

    public var localPort: UInt16 { local.port }
    var localAddress: QuicAddress { local }

    /// Time since the last packet arrived, from anywhere. Call on `queue`.
    var silence: Duration? { lastHeard.map { .now - $0 } }

    /// The same, split by where the packet came from, so a path that looks alive only because the relay keeps answering can be told from one carrying the peer's packets. Call on `queue`.
    var relaySilence: Duration? { lastHeardFromRelay.map { .now - $0 } }
    var elsewhereSilence: Duration? { lastHeardFromElsewhere.map { .now - $0 } }

    /// A question to `address` that the Mac answers from the socket it arrives on, so an answer proves the route both ways. Call on `queue`.
    func sendProbe(to address: QuicAddress) {
        guard !closed else { return }
        let question = DirectProbe.request()
        probeQuestions[address] = Array(((probeQuestions[address] ?? []) + [(question: question, askedAt: .now)]).suffix(4))
        write(question, to: address)
    }

    /// How long the last answer from `address` took to come back. Call on `queue`.
    func probeRoundTrip(of address: QuicAddress) -> Duration? { probeRoundTrips[address] }

    /// When a packet of the connection last arrived, in ``SessionClock`` seconds. Safe from any thread.
    public var lastHeardAt: TimeInterval? { heardAt.withLock { $0 } }

    /// Where answers came from since the last call. Call on `queue`.
    func takeProbeReplies() -> [QuicAddress] {
        defer { probeReplies = [] }
        return Array(probeReplies)
    }

    /// One byte to `address`: no QUIC stack reads it, but it opens this end's NAT to that address, so the peer's packets are let in. Call on `queue`.
    func knock(_ address: QuicAddress) {
        guard !closed else { return }
        write(Data([0]), to: address)
    }

    /// Repeats the bare-token bind, so the relay keeps this end's route while the session runs elsewhere and has it to fall back to. Call on `queue`.
    func refreshRelayBinding() {
        guard !closed else { return }
        bindRelay()
    }

    var relayAddress: QuicAddress? { relay?.address }

    /// Adopts a relay route mid-session and binds it at once.
    func useRelay(_ route: RelayRoute) {
        queue.async { [self] in
            relay = route
            bindRelay()
        }
    }

    /// The connection once there is one. Not for use on `queue`.
    public var currentConnection: QuicConnection? { queue.sync { connection } }

    /// Sends what the connection has queued. Call on `queue` after writing to it.
    public func flush() {
        guard let connection, !closed else { return }
        pacer.submit(connection.outgoing())
        events.onFlushed?()
        rearmTimer()
    }

    /// Call on `queue`.
    var hasPacedPackets: Bool { !pacer.isEmpty }

    /// Call on `queue`.
    func writePacedNow() {
        guard !closed else { return }
        pacer.writeAll()
    }

    public func cancel() {
        queue.async { [self] in
            guard !closed else { return }
            closed = true
            relayStream?.cancel()
            timer?.cancel()
            source?.cancel()
        }
    }

    // MARK: - On `queue`

    private func startReading() {
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in self?.readAll() }
        source.setCancelHandler { [fd] in Darwin.close(fd) }
        self.source = source
        source.resume()
    }

    private func readAll() {
        var buffer = [UInt8](repeating: 0, count: 2048)
        var received = false
        while true {
            var storage = sockaddr_storage()
            var length = socklen_t(MemoryLayout<sockaddr_storage>.size)
            let read = withUnsafeMutablePointer(to: &storage) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { recvfrom(fd, &buffer, buffer.count, MSG_DONTWAIT, $0, &length) }
            }
            guard read > 0 else { break }
            if receivePacket(Data(buffer[0..<read]), from: QuicAddress(storage: storage, length: length)) { received = true }
        }
        if received { afterReceiving() }
    }

    /// Hands one packet to the connection, from the socket or from the relay's TCP carrier. True when quiche took it. Call on `queue`.
    func receivePacket(_ packet: Data, from: QuicAddress) -> Bool {
        if packet.first == 0, DirectProbe.isReply(packet) {
            if let asked = probeQuestions[from]?.first(where: { DirectProbe.reply(packet, answers: $0.question) }) {
                probeReplies.insert(from)
                probeRoundTrips[from] = .now - asked.askedAt
            }
            return false
        }
        if packet == RelayStreamFrames.pong || packet == RelayStreamFrames.ping {
            // A ping only reaches here from a relay too old to answer it; as a first packet quiche would take it for a connection.
            if from == relay?.address, packet == RelayStreamFrames.pong { relayAnswered = true }
            return false
        }
        if connection == nil {
            guard let accepted = try? QuicConnection.accept(local: local, peer: from, configuration: configuration) else { return false }
            connection = accepted
            quicLog.notice("a peer arrived from \(from.description, privacy: .public)")
        }
        guard let receipt = connection?.receive(packet, from: from, to: local), receipt != .refused else { return false }
        // Only a packet quiche counted is hearing the peer; junk, knocks and forgeries must not keep a dead path looking alive. An unread one still returns true: a stateless reset closes the connection without counting a packet.
        guard receipt == .taken else { return true }
        if from != relay?.address, connection?.isEstablished == true, strangers.insert(from).inserted {
            quicLog.notice("a packet from \(from.description, privacy: .public), not the relay")
        }
        lastHeard = .now
        heardAt.withLock { $0 = SessionClock.seconds() }
        if from == relay?.address { lastHeardFromRelay = .now } else { lastHeardFromElsewhere = .now }
        return true
    }

    /// Call on `queue` after a batch of packets was taken.
    func afterReceiving() {
        guard let connection else { return }
        events.onActivity?(connection)
        flush()
        reportIfClosed()
    }

    private func reportIfClosed() {
        guard let connection, connection.isClosed, !reportedClosed else { return }
        reportedClosed = true
        events.onClosed?(connection)
    }

    private func rearmTimer() {
        timer?.cancel()
        timer = nil
        guard let connection, let timeout = connection.timeout else { return }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        let (seconds, attoseconds) = timeout.components
        let nanoseconds = Int(seconds) * 1_000_000_000 + Int(attoseconds / 1_000_000_000)
        timer.schedule(deadline: .now() + .nanoseconds(max(0, nanoseconds)))
        timer.setEventHandler { [weak self] in
            guard let self, let connection = self.connection else { return }
            connection.onTimeout()
            self.events.onActivity?(connection)
            self.flush()
            self.reportIfClosed()
        }
        self.timer = timer
        timer.resume()
    }
}
