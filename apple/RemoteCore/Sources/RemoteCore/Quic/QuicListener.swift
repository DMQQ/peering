import Darwin
import Foundation
import os

private let listenerLog = Logger(subsystem: "pl.dmq.peering", category: "quic")

/// One UDP port serving any number of QUIC connections, each handed out as a ``QuicFrameLink``: the Mac's end of every session. A packet goes to the connection whose ids include its destination id; an Initial for an unknown id opens a new one.
///
/// Relay allocations are attached as extra sockets (``attachRelay(_:)``) feeding the same table, so a phone whose session began on the LAN can move it through the relay and arrive on the connection it already has. Replies to an address go out through the socket that address was last heard on.
///
/// `@unchecked Sendable`: all mutable state is touched only on `queue`.
public final class QuicListener: @unchecked Sendable {
    public let queue: DispatchQueue
    let fd: Int32
    let local: QuicAddress
    private let configuration: QuicConfiguration
    private var source: DispatchSourceRead?
    var entries: [ObjectIdentifier: Entry] = [:]
    private var byID: [Data: ObjectIdentifier] = [:]
    var ports: [Int32: RelayPort] = [:]
    var housekeeping: DispatchSourceTimer?
    /// This Mac's global IPv6 addresses, each knocked from: the phone may check any of them. Refreshed by housekeeping.
    var ownIPv6 = OwnIPv6Sources()
    private var closed = false

    static let relayArrivalWindow: Duration = .seconds(30)
    /// The relay forgets a route it has not heard from; a port in use repeats its bind this often.
    static let relayRefreshInterval: Duration = .seconds(10)
    /// A port its connection stopped using (it moved back to the LAN) is closed after this; a phone needing the relay again asks for a new allocation.
    static let relayDisuseLimit: Duration = .seconds(120)
    /// Half-open connections hold TLS state for a stranger; without these caps a flood of Initials exhausts the Mac.
    static let halfOpenLimit = 64
    static let halfOpenPerSourceLimit = 8
    /// Shorter than the idle timeout, which is long for a backgrounded phone's sake.
    static let handshakeDeadline: Duration = .seconds(10)

    /// The owner's callbacks, public as the properties in `QuicListener+Handlers.swift`. Bare properties were assigned from the owner's thread while `queue` was already reading them.
    let linkHandler: LateHandler<@Sendable (QuicFrameLink, QuicEndpoint.RelayRoute?) -> Void>
    let relayAdoptedHandler: LateHandler<@Sendable (QuicFrameLink, QuicEndpoint.RelayRoute) -> Void>
    let relayCarriedOverTCPHandler: LateHandler<@Sendable () -> Void>
    let relayUnusedHandler: LateHandler<@Sendable () -> Void>

    public enum Failure: Error {
        case socket(Int32)
    }

    public init(port: UInt16, configuration: QuicConfiguration, label: String, handlers: Handlers = Handlers()) throws {
        let (fd, local) = try QuicEndpoint.openSocket(port: port)
        self.fd = fd
        self.local = local
        self.configuration = configuration
        PacketInfo.enable(on: fd)
        let queue = DispatchQueue(label: label)
        self.queue = queue
        linkHandler = LateHandler(queue: queue, handler: handlers.onLink)
        relayAdoptedHandler = LateHandler(queue: queue, handler: handlers.onRelayAdopted)
        relayCarriedOverTCPHandler = LateHandler(queue: queue, handler: handlers.onRelayCarriedOverTCP)
        relayUnusedHandler = LateHandler(queue: queue, handler: handlers.onRelayUnused)
        queue.async { [self] in
            source = startReading(fd, port: nil)
            startHousekeeping()
        }
    }

    public var localPort: UInt16 { local.port }

    var halfOpenCount: Int { queue.sync { entries.values.filter(\.isHalfOpen).count } }

    func tend(at now: ContinuousClock.Instant) { queue.sync { tendPorts(now: now) } }

    /// Waits behind the relay as well: a socket of its own, bound to the relay with `route`'s token, whose packets join the same connections.
    public func attachRelay(_ route: QuicEndpoint.RelayRoute) throws {
        let (portFD, _) = try QuicEndpoint.openSocket(port: 0)
        queue.async { [self] in
            guard !closed else {
                Darwin.close(portFD)
                return
            }
            let port = RelayPort(fd: portFD, route: route)
            ports[portFD] = port
            port.source = startReading(portFD, port: port)
            bind(port)
            probeRelay(port)
        }
    }

    public func cancel() {
        queue.async { [self] in stopOnQueue() }
    }

    /// For a process about to exit: an asynchronous cancel never ran, and each phone sat out its silence watchdog.
    public func cancelAndWait() {
        queue.sync { stopOnQueue() }
    }

    private func stopOnQueue() {
        guard !closed else { return }
        // The closes go out before `closed` is set, which the pacer checks. Every link is told, or phones hear nothing until their watchdogs fire and the Mac's waiting sends never finish.
        let stopping = Array(entries.values)
        for entry in stopping {
            entry.timer?.cancel()
            entry.connection.close(reason: "listener stopped")
            flush(entry)
            entry.pacer?.writeAll()
        }
        closed = true
        entries = [:]
        byID = [:]
        for entry in stopping { entry.link.closed() }
        housekeeping?.cancel()
        for port in ports.values {
            port.source?.cancel()
            port.carrier?.cancel()
        }
        ports = [:]
        source?.cancel()
    }

    // MARK: - On `queue`

    private func startReading(_ descriptor: Int32, port: RelayPort?) -> DispatchSourceRead {
        let source = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: queue)
        source.setEventHandler { [weak self, weak port] in
            guard let self else { return }
            if let port { readAll(port.fd, port: port) } else { readAll(fd, port: nil) }
        }
        source.setCancelHandler { Darwin.close(descriptor) }
        source.resume()
        return source
    }

    private func readAll(_ descriptor: Int32, port: RelayPort?) {
        var buffer = [UInt8](repeating: 0, count: 2048)
        var touched: Set<ObjectIdentifier> = []
        while true {
            guard let received = PacketInfo.receive(descriptor, into: &buffer) else { break }
            take(Data(buffer[0..<received.count]), from: received.from, to: received.to, port: port, descriptor: descriptor, touched: &touched)
        }
        serve(all: touched)
    }

    /// One packet, from a socket or from a relay port's TCP carrier. Connections it reached are added to `touched`.
    func take(_ packet: Data, from: QuicAddress, to: in6_addr?, port: RelayPort?, descriptor: Int32, touched: inout Set<ObjectIdentifier>) {
        if let port, isRelayProbe(packet, from: from, port: port) { return }
        if let answer = DirectProbe.reply(to: packet) {
            write(answer, to: from, from: to, through: descriptor)
            return
        }
        guard let header = QuicConnection.header(of: packet) else { return }
        let existing = byID[header.destinationID]
        let opensConnection = existing == nil && header.isInitial
        guard let key = existing ?? (opensConnection ? accept(from: from, port: port) : nil),
              let entry = entries[key] else { return }
        // A client repeats its first Initial under its own random id until it hears a reply; that repeat must reach this connection and not open another.
        if opensConnection { entry.initialID = header.destinationID; byID[header.destinationID] = key }
        // Every path is fed as arriving on the listener's own address: quiche keys paths by both addresses, and which socket carried a packet is this class's business, kept in `replyVia`.
        let receipt = entry.connection.receive(packet, from: from, to: local)
        if receipt == .refused || (receipt == .unread && existing == nil) {
            if existing == nil {
                if receipt == .refused { sendRefusal(of: entry, to: from, from: to, port: port) }
                remove(key)
                // Told, or its owner keeps it for good: the Mac holds a link with no session yet by the link's own callback.
                entry.link.closed()
            }
            return
        }
        // An unread packet may still have closed the connection (a stateless reset), so serve looks, but nothing about the path is learned from it.
        touched.insert(key)
        guard receipt == .taken else { return }
        entry.lastHeard = .now
        noteArrival(of: entry, key: key, from: from, to: to, port: port, wasKnown: existing != nil)
    }

    func serve(all touched: Set<ObjectIdentifier>) {
        for key in touched {
            guard let entry = entries[key] else { continue }
            serve(entry, key: key)
        }
    }

    private func noteArrival(of entry: Entry, key: ObjectIdentifier, from: QuicAddress, to: in6_addr?, port: RelayPort?, wasKnown: Bool) {
        guard let port else {
            entry.replyVia[from] = nil
            entry.replyFrom[from] = to
            return
        }
        entry.replyVia[from] = port.fd
        port.lastHeard = .now
        guard port.owner == nil else { return }
        port.owner = key
        if wasKnown {
            listenerLog.notice("a connection moved onto the relay")
            let (link, route) = (entry.link, port.route)
            relayAdoptedHandler.report { $0(link, route) }
        }
    }

    private func accept(from peer: QuicAddress, port: RelayPort?) -> ObjectIdentifier? {
        // Through a relay port every stranger shares the relay's address, so that port is the source that is counted.
        let source = port.map { "relay-\($0.fd)" } ?? peer.hostText
        let halfOpen = entries.values.filter(\.isHalfOpen)
        guard halfOpen.count < Self.halfOpenLimit,
              halfOpen.filter({ $0.source == source }).count < Self.halfOpenPerSourceLimit
        else { return nil }
        guard !closed, let connection = try? QuicConnection.accept(local: local, peer: peer, configuration: configuration) else { return nil }
        let entryBox = EntryBox()
        let link = QuicFrameLink(carrier: QuicFrameLink.Carrier(
            queue: queue,
            flush: { [weak self] in
                guard let self, let entry = entryBox.entry as? Entry else { return }
                flush(entry)
            },
            cancel: { [weak self] in
                guard let self, let entry = entryBox.entry as? Entry, entries[ObjectIdentifier(entry)] != nil else { return }
                remove(ObjectIdentifier(entry))
                // Told, or a session the Mac closed itself never hears that it ended: the watchdog then "ends" a silent phone every 5 s forever.
                entry.link.closed()
            },
            paths: { [weak self] in
                guard let self, let entry = entryBox.entry as? Entry else { return nil }
                return pathSockets(for: entry)
            },
            hasPacedPackets: { (entryBox.entry as? Entry)?.pacer?.isEmpty == false },
            writePacedNow: { (entryBox.entry as? Entry)?.pacer?.writeAll() }
        ), peerAddress: peer)
        let entry = Entry(connection: connection, link: link, source: source)
        entryBox.entry = entry
        let key = ObjectIdentifier(entry)
        entries[key] = entry
        registerIDs(of: entry, key: key)
        listenerLog.notice("a phone opened a QUIC connection from \(peer.description, privacy: .public)\(port == nil ? "" : " through the relay", privacy: .public)")
        let route = port?.route
        linkHandler.report { $0(link, route) }
        return key
    }

    private func serve(_ entry: Entry, key: ObjectIdentifier) {
        entry.link.activity(on: entry.connection)
        registerIDs(of: entry, key: key)
        if entry.connection.isEstablished { releaseInitialID(of: entry, key: key) }
        flush(entry)
        if entry.connection.isClosed {
            remove(key)
            entry.link.closed()
        }
    }

    /// Picks up ids issued since the last look (the spares a migration will use) and drops the ones the peer retired.
    private func registerIDs(of entry: Entry, key: ObjectIdentifier) {
        guard case let ids = Set(entry.connection.sourceIDs), ids != entry.ids else { return }
        for id in entry.ids.subtracting(ids) where byID[id] == key { byID[id] = nil }
        for id in ids { byID[id] = key }
        entry.ids = ids
    }

    private func releaseInitialID(of entry: Entry, key: ObjectIdentifier) {
        guard let id = entry.initialID else { return }
        if byID[id] == key { byID[id] = nil }
        entry.initialID = nil
    }

    private func flush(_ entry: Entry) {
        let pacer = entry.pacer ?? QuicPacer(queue: queue) { [weak self, weak entry] packet in
            // A paced packet can fall due after the listener closed its descriptor, whose number may already belong to another file.
            guard let self, let entry, !closed else { return }
            send(packet, for: entry)
        }
        entry.pacer = pacer
        pacer.submit(entry.connection.outgoing())
        entry.link.afterFlush()
        rearmTimer(entry)
    }

    private func rearmTimer(_ entry: Entry) {
        entry.timer?.cancel()
        entry.timer = nil
        guard let timeout = entry.connection.timeout else { return }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        let (seconds, attoseconds) = timeout.components
        let nanoseconds = Int(seconds) * 1_000_000_000 + Int(attoseconds / 1_000_000_000)
        timer.schedule(deadline: .now() + .nanoseconds(max(0, nanoseconds)))
        let key = ObjectIdentifier(entry)
        timer.setEventHandler { [weak self] in
            guard let self, let entry = self.entries[key] else { return }
            entry.connection.onTimeout()
            serve(entry, key: key)
        }
        entry.timer = timer
        timer.resume()
    }

    func remove(_ key: ObjectIdentifier) {
        guard let entry = entries.removeValue(forKey: key) else { return }
        entry.timer?.cancel()
        for id in entry.ids where byID[id] == key { byID[id] = nil }
        releaseInitialID(of: entry, key: key)
        for port in ports.values where port.owner == key { close(port) }
    }
}
