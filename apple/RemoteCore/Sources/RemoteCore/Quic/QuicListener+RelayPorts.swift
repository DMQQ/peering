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
                    if ownIPv6.isEmpty { write(Data([0]), to: address, through: fd) }
                    for source in ownIPv6 { write(Data([0]), to: address, from: source, through: fd) }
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
        // The relay forwards by the token in front; a peer reached directly through the same socket gets the packet bare.
        let bytes = packet.destination == port.route.address ? port.route.token + packet.bytes : packet.bytes
        write(bytes, to: packet.destination, through: port.fd)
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
        write(port.route.token, to: port.route.address, through: port.fd)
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
        ownIPv6 = HostCandidates.globalIPv6Addresses()
        for (key, entry) in entries where entry.isHalfOpen && now - entry.opened > Self.handshakeDeadline {
            remove(key)
            entry.link.closed()
        }
        for port in ports.values {
            guard port.owner != nil else {
                if now - port.opened > Self.relayArrivalWindow { close(port) }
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
    }
}
