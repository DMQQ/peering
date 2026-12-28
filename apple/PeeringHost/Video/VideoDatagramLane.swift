import Foundation
import PeeringKit
import RemoteCore
import os

private let videoLog = Logger(subsystem: "pl.dmq.peering.host", category: "video")

/// The relay's datagram path, as the video pipeline sees it: a socket to send on, and the sealing
/// that makes what goes out unreadable to the relay in the middle.
final class VideoDatagramLane: @unchecked Sendable {
    let lock = NSLock()
    let socket: VideoDatagramSocket
    /// Its own lock, taken by nothing else: sealing a keyframe takes a while, and what the client sends must not wait for it.
    private let sealer: OSAllocatedUnfairLock<VideoDatagramSealer>

    /// Opens what the client seals. Its replay window is state, so it is opened with in place: a copy would accept a replayed datagram as fresh.
    private let opener: OSAllocatedUnfairLock<VideoDatagramOpener>

    private var directPeer: (host: String, port: UInt16)?

    /// Where pointer movement that arrived straight from the client is applied.
    var onInput: (@Sendable (RemoteCommand) -> Void)?
    private var inputOrder = DirectInputOrder()
    /// What the direct path pressed and has not released, so closing the lane lets go of it.
    private var heldInput = HeldInputLedger()

    /// Kept so the outcome is logged once per change rather than per probe.
    var probeStatus: ClientSession.DirectPath = .notTried

    /// The kind of the phone's direct path, nil while it goes through the relay.
    var directKind: PathKind? {
        lock.withLock {
            guard case .open(let peer) = probeStatus, let parsed = DirectCandidates.parse(peer), let address = QuicAddress(host: parsed.host, port: parsed.port) else { return nil }
            return Candidate.kind(of: address, publicIPv4: .punched, onTailnet: false)
        }
    }

    var discoveryFailure: String?

    var directPathFacts: HostEventCodes.DirectPathFacts {
        lock.withLock { HostEventCodes.DirectPathFacts(outcome: probeStatus, portMapping: portMappingResult) }
    }

    let relay: RelaySession
    private let announcesCandidates: Bool
    private let controlBridge: RelayControlBridge?
    private var portMapping: UDPPortMapping?
    /// The public address the router forwards to this Mac.
    private var mappedAddress: String?
    private var portMappingResult: PortMappingResult = .notAsked

    var probeTask: Task<Void, Never>?
    private var networkObserver: NetworkChangeObserver?
    /// Once the lane has failed or been cancelled, no later race may install a fresh probe task.
    var stopped = false

    /// - Throws: when the relay's allocation is unusable (a token of the wrong size or an invalid port).
    init(relay: RelaySession, secret: Data, announcesCandidates: Bool, controlBridge: RelayControlBridge?) throws {
        self.relay = relay
        self.controlBridge = controlBridge
        self.announcesCandidates = announcesCandidates
        socket = try VideoDatagramSocket(
            host: relay.videoHost,
            port: relay.videoPort,
            token: relay.videoToken,
            label: "pl.dmq.peering.host.video.datagrams"
        )
        let schedule = VideoKeySchedule(secret: secret)
        sealer = OSAllocatedUnfairLock(initialState: try schedule.sealer(token: relay.videoToken, direction: .hostToClient))
        opener = OSAllocatedUnfairLock(uncheckedState: schedule.opener(direction: .clientToHost))
    }

    func start() {
        socket.onFailure = { [weak self] error in
            videoLog.error("the video datagram socket failed: \(error.localizedDescription, privacy: .public)")
            self?.stopProbing()
        }
        socket.onDatagram = { [weak self] datagram, source in
            self?.accept(datagram, from: source)
        }
        socket.start()
        let send: @Sendable (Data) -> Void = { [weak self] payload in
            guard let self else { return }
            let sealed = self.seal(kind: .stream, payload: payload)
            if !sealed.isEmpty { self.socket.sendDirect(sealed) { _ in } }
        }
        let isLive: @Sendable () -> Bool = { [weak self] in self?.socket.pathIsLive == true }
        if let link = controlBridge?.streamLink, link.isInUse {
            // The control connection stays on the relay's TCP; only per-stream traffic rides the lane, so one loss stalls one stream.
            link.attachLane(send: send, isLive: isLive)
        } else {
            controlBridge?.attachDirect(
                send: { [weak self] frame in
                    guard let self else { return }
                    let sealed = self.seal(kind: .controlPipe, payload: frame)
                    if !sealed.isEmpty { self.socket.sendDirect(sealed) { _ in } }
                },
                isLive: isLive
            )
        }
        beginDirectPath()
        beginPortMapping()
        let observer = NetworkChangeObserver { [weak self] in self?.networkChanged() }
        let kept = lock.withLock { () -> Bool in
            guard !stopped else { return false }
            networkObserver = observer
            return true
        }
        if !kept { observer.cancel() }
    }

    /// The proven path belonged to the old network: forget it and knock afresh.
    private func networkChanged() {
        lock.withLock { directPeer = nil }
        socket.pathChanged()
        beginDirectPath()
    }

    private func beginPortMapping() {
        guard announcesCandidates else { return }
        let mapping = UDPPortMapping(internalPort: socket.localPort) { [weak self] result, address in
            guard let self else { return }
            lock.withLock {
                mappedAddress = address
                portMappingResult = result
            }
        }
        // A lane already stopped has no later call to stop what is started here.
        let kept = lock.withLock { () -> Bool in
            guard !stopped else { return false }
            portMapping = mapping
            return true
        }
        if kept { mapping.start() }
    }

    /// Tells the client, over the relay lane, where the router forwards to this Mac, so a client that cannot punch through can still send there.
    func announceCandidates() {
        guard announcesCandidates else { return }
        let announcement = DirectCandidates.announcement(
            mapped: lock.withLock { mappedAddress },
            pathIsOpen: socket.pathIsLive
        )
        guard let announcement, let payload = try? MessageCodec.encode(announcement) else { return }
        let sealed = seal(kind: .directCandidates, payload: payload)
        if !sealed.isEmpty { socket.send(sealed) { _ in } }
    }

    /// Takes a datagram that arrived straight from the client, and sends the picture back the same way from then on.
    private func accept(_ datagram: Data, from source: VideoDatagramSocket.Source) {
        let frame = opener.withLock { try? $0.open(datagram) }
        guard let frame else { return }
        if case .peer(let host, let port) = source { confirmPeer(host: host, port: port) }

        // Sealed through the lane's one sealer: its counter is the AEAD nonce, so a second sealer would reuse one.
        // Answered on the path the ping came by, since it measures that path.
        if frame.kind == .ping {
            let pong = seal(kind: .pong, payload: frame.payload)
            guard !pong.isEmpty else { return }
            if case .peer = source {
                socket.sendDirect(pong) { _ in }
            } else {
                socket.send(pong) { _ in }
            }
            return
        }

        if frame.kind == .controlPipe {
            controlBridge?.receiveDirect(frame.payload)
            return
        }

        if frame.kind == .stream {
            controlBridge?.streamLink.receivedOnLane(frame.payload)
            return
        }

        if frame.kind == .directCommand {
            receiveDirectCommand(frame, from: source)
            return
        }

    }

    /// An authenticated datagram arrived from this address: the picture goes back to it, and the path counts as live.
    private func confirmPeer(host: String, port: UInt16) {
        do {
            try socket.adoptPeer(host: host, port: port)
        } catch {
            Analytics.failed(error, in: .network, context: ["operation": "use client direct address"])
            videoLog.error("the client's direct address could not be used: \(error.localizedDescription, privacy: .public)")
            _ = record(.addressUnusable(peer: "\(host):\(port)"))
            return
        }
        let moved = lock.withLock { () -> Bool in
            let changed = directPeer?.host != host || directPeer?.port != port
            directPeer = (host, port)
            return changed
        }
        guard moved else { return }
        videoLog.notice("the client is reachable directly at \(host, privacy: .public):\(port, privacy: .public)")
        _ = record(.open(peer: "\(host):\(port)"))
    }

    /// Applied only from the address already proven by a probe, and only for commands a loss or reordering cannot hurt.
    private func receiveDirectCommand(_ frame: Frame, from source: VideoDatagramSocket.Source) {
        guard case .peer(let host, let port) = source,
              let message = try? MessageCodec.decode(DirectCommand.self, from: frame.payload),
              DirectCommand.isEligible(message.command)
        else { return }
        let apply: (@Sendable (RemoteCommand) -> Void)? = lock.withLock {
            guard directPeer?.host == host, directPeer?.port == port,
                  inputOrder.accepts(message.sequence)
            else { return nil }
            heldInput.observe(message.command)
            return onInput
        }
        apply?(message.command)
    }

    func cancel() {
        let release = lock.withLock { () -> (commands: [RemoteCommand], apply: (@Sendable (RemoteCommand) -> Void)?) in
            (heldInput.releaseCommands(), onInput)
        }
        for command in release.commands { release.apply?(command) }
        stopProbing()
        socket.cancel()
    }

    private func stopProbing() {
        let (task, mapping, observer) = lock.withLock { () -> (Task<Void, Never>?, UDPPortMapping?, NetworkChangeObserver?) in
            stopped = true
            let task = probeTask
            let mapping = portMapping
            let observer = networkObserver
            probeTask = nil
            portMapping = nil
            networkObserver = nil
            return (task, mapping, observer)
        }
        task?.cancel()
        mapping?.stop()
        observer?.cancel()
    }

    var sentDatagrams: Int { socket.sentDatagrams }

    func setParityGroup(_ group: Int) {
        sealer.withLock { $0.parityGroup = ParityPolicy.clamped(group) }
    }

    func seal(kind: MessageKind, payload: Data) -> [Data] {
        sealer.withLock { $0.seal(kind: kind, payload: payload) }
    }

    func send(_ datagrams: [Data], completion: @escaping @Sendable (Error?) -> Void) {
        socket.send(datagrams, completion: completion)
    }

    func sendUrgent(_ datagrams: [Data]) {
        socket.sendUrgent(datagrams) { _ in }
    }
}
