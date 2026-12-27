import Darwin
import Foundation

extension QuicListener {
    // MARK: - Relay ports

    /// The relay port this connection uses most recently, which is where it knocks and keeps a route.
    func pathSockets(for entry: Entry) -> QuicFrameLink.PathSockets {
        let key = ObjectIdentifier(entry)
        let port = ports.values.filter { $0.owner == key }.max { ($0.lastHeard ?? $0.opened) < ($1.lastHeard ?? $1.opened) }
        return QuicFrameLink.PathSockets(
            local: local,
            relay: port?.route.address,
            silence: entry.lastHeard.map { .now - $0 },
            knock: { [weak self] address in
                guard let self else { return }
                // IPv6 from the listener's own socket: the phone checks this Mac's announced address, whose port is that socket's, and the firewall admits only the pair the knock went out on.
                // From each of this Mac's addresses: the phone checks every one announced, and each needs its own opening.
                if QuicDirectPathPolicy.isNativeIPv6(address) {
                    if ownIPv6.addresses.isEmpty { write(Data([0]), to: address, through: fd) }
                    for source in ownIPv6.addresses { write(Data([0]), to: address, from: source, through: fd) }
                    entry.replyVia[address] = nil
                    return
                }
                guard let port else { return }
                // Through the relay port: the phone probes the address the relay saw for this Mac, which is that socket's mapping in the router.
                write(Data([0]), to: address, through: port.fd)
                entry.replyVia[address] = port.fd
            },
            refreshRelayBinding: { [weak self] in
                guard let self, let port else { return }
                bind(port)
            }
        )
    }

    func send(_ packet: QuicConnection.Packet, for entry: Entry) {
        guard let viaFD = entry.replyVia[packet.destination], let port = ports[viaFD] else {
            write(packet.bytes, to: packet.destination, from: entry.replyFrom[packet.destination], through: fd)
            return
        }
        // A peer reached directly through the same socket gets the packet bare.
        if packet.destination == port.route.address {
            writeToRelay(packet.bytes, through: port)
        } else {
            write(packet.bytes, to: packet.destination, through: port.fd)
        }
    }

    /// From `source` when given and still this Mac's; otherwise the kernel picks.
    func write(_ bytes: Data, to destination: QuicAddress, from source: in6_addr?, through descriptor: Int32) {
        if let source, PacketInfo.send(bytes, to: destination, from: source, through: descriptor) { return }
        write(bytes, to: destination, through: descriptor)
    }

    func write(_ bytes: Data, to destination: QuicAddress, through descriptor: Int32) {
        bytes.withUnsafeBytes { buffer in
            destination.withSockaddr { pointer, length in
                _ = sendto(descriptor, buffer.baseAddress, buffer.count, 0, pointer, length)
            }
        }
    }

    /// The token alone tells the relay where this port is.
    func bind(_ port: RelayPort) {
        port.lastBound = .now
        writeToRelay(Data(), through: port)
    }

    /// The relay forwards by the token in front. A port moved to TCP sends no more UDP: the relay keeps one address for each end.
    private func writeToRelay(_ payload: Data, through port: RelayPort) {
        if let carrier = port.carrier {
            carrier.send(payload)
        } else {
            write(port.route.token + payload, to: port.route.address, through: port.fd)
        }
    }

    /// Nobody can reach a port the relay never heard from, and one lost datagram was enough for that: ask until it answers, then try TCP.
    func probeRelay(_ port: RelayPort) {
        guard port.route.stream != nil else { return }
        for delay in [0.0, 0.4, 0.8] {
            queue.asyncAfter(deadline: .now() + delay) { [weak self, weak port] in
                guard let self, let port, isWaitingForRelay(port) else { return }
                write(port.route.token + RelayStreamFrames.ping, to: port.route.address, through: port.fd)
            }
        }
        queue.asyncAfter(deadline: .now() + 1.5) { [weak self, weak port] in
            guard let self, let port, isWaitingForRelay(port) else { return }
            carryOverTCP(port)
        }
    }

    private func isWaitingForRelay(_ port: RelayPort) -> Bool {
        ports[port.fd] === port && port.owner == nil && !port.answered && port.carrier == nil
    }

    /// The relay's answer to a ping, or our ping forwarded back by a relay too old to answer it: neither is for quiche.
    func isRelayProbe(_ packet: Data, from: QuicAddress, port: RelayPort) -> Bool {
        guard packet == RelayStreamFrames.pong || packet == RelayStreamFrames.ping else { return false }
        if packet == RelayStreamFrames.pong, from == port.route.address { port.answered = true }
        return true
    }

    private func carryOverTCP(_ port: RelayPort) {
        guard let route = port.route.stream,
              let carrier = RelayStreamCarrier(route: route, token: port.route.token, queue: queue) else { return }
        carrier.onPacket = { [weak self, weak port] packet in
            guard let self, let port else { return }
            var touched: Set<ObjectIdentifier> = []
            take(packet, from: port.route.address, to: nil, port: port, descriptor: port.fd, touched: &touched)
            serve(all: touched)
        }
        // An older relay closes a video token on its TCP port; UDP stays the route then.
        carrier.onFailed = { [weak self, weak port, weak carrier] in
            guard let self, let port, port.carrier === carrier else { return }
            port.carrier = nil
            bind(port)
        }
        port.carrier = carrier
        bind(port)
        relayCarriedOverTCPHandler.report { $0() }
    }

    func startHousekeeping() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 2, repeating: 2)
        timer.setEventHandler { [weak self] in self?.tendPorts() }
        housekeeping = timer
        timer.resume()
    }

    /// Drops handshakes past their deadline, keeps a port's relay route alive while its connection uses it, and closes ports nobody came to or that have fallen out of use.
    func tendPorts(now: ContinuousClock.Instant = .now) {
        ownIPv6.refresh(now: now)
        for (key, entry) in entries where entry.isHalfOpen && now - entry.opened > Self.handshakeDeadline {
            remove(key)
            entry.link.closed()
        }
        for port in ports.values {
            guard port.owner != nil else {
                if now - port.opened > Self.relayArrivalWindow {
                    if !entries.values.contains(where: { $0.opened >= port.opened }) { relayUnusedHandler.report { $0() } }
                    close(port)
                }
                continue
            }
            let idle = now - (port.lastHeard ?? port.opened)
            if idle > Self.relayDisuseLimit {
                close(port)
            } else if idle < Self.relayRefreshInterval * 2, now - port.lastBound >= Self.relayRefreshInterval {
                bind(port)
            }
        }
    }

    func close(_ port: RelayPort) {
        ports[port.fd] = nil
        for entry in entries.values {
            entry.replyVia = entry.replyVia.filter { $0.value != port.fd }
        }
        port.source?.cancel()
        port.carrier?.cancel()
    }
}
