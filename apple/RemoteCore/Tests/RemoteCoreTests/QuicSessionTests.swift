import Foundation
import Security
import Testing

@testable import RemoteCore

/// Two ``QuicSession``s joined by an in-memory network that can lose packets and change addresses. No sockets: packets are moved by hand, which is what makes loss and migration repeatable.
final class SimulatedNetwork {
    let phone: QuicSession
    var mac: QuicSession?
    private let macConfiguration: QuicConfiguration
    /// Where the phone's packets appear to come from; changing it is a NAT rebinding or a new network.
    var phoneAddress = QuicAddress.fixture("10.0.0.2:40000")
    let relayAddress = QuicAddress.fixture("203.0.113.1:20190")
    let directAddress = QuicAddress.fixture("198.51.100.7:51517")
    var lossEvery: Int?
    /// Addresses whose packets go nowhere, like a Mac's LAN address seen from cellular.
    var unreachable: Set<QuicAddress> = []
    private var sentCount = 0
    var arrived: (phone: [Frame], mac: [Frame]) = ([], [])
    /// Runs as each frame reaches the phone, after it is recorded and before the next is read.
    var onPhoneFrame: ((Frame) -> Void)?
    private(set) var lastPhoneDestination: QuicAddress?
    private(set) var largestMacPacket = 0

    init(phone: QuicConfiguration, mac: QuicConfiguration) throws {
        let connection = try QuicConnection.connect(local: QuicAddress.fixture("10.0.0.2:40000"), peer: relayAddress, configuration: phone)
        self.phone = QuicSession(connection: connection, isClient: true)
        macConfiguration = mac
    }

    private func dropsThis() -> Bool {
        sentCount += 1
        guard let lossEvery else { return false }
        return sentCount % lossEvery == 0
    }

    /// One round: the phone's packets to the Mac, then the Mac's back, then any timers that are due.
    func step() throws {
        phone.writeUnsent()
        for packet in phone.connection.outgoing() where !unreachable.contains(packet.destination) && !dropsThis() {
            lastPhoneDestination = packet.destination
            if mac == nil {
                mac = QuicSession(connection: try QuicConnection.accept(local: packet.destination, peer: phoneAddress, configuration: macConfiguration), isClient: false)
            }
            mac?.connection.receive(packet.bytes, from: phoneAddress, to: packet.destination)
        }
        if let mac {
            try mac.deliverFrames { arrived.mac.append($0) }
            mac.writeUnsent()
            for packet in mac.connection.outgoing() where !dropsThis() {
                largestMacPacket = max(largestMacPacket, packet.bytes.count)
                phone.connection.receive(packet.bytes, from: macSourceAddress(for: packet.destination), to: packet.destination)
            }
        }
        try phone.deliverFrames {
            arrived.phone.append($0)
            onPhoneFrame?($0)
        }
        for connection in [phone.connection, mac?.connection].compactMap({ $0 }) {
            if let timeout = connection.timeout, timeout <= .milliseconds(1) { connection.onTimeout() }
        }
    }

    /// The Mac answers from whichever of its addresses the phone used last: the relay unless the phone has moved to the direct one.
    var macAnswersFrom: QuicAddress?
    private func macSourceAddress(for _: QuicAddress) -> QuicAddress { macAnswersFrom ?? relayAddress }

    func run(until done: () -> Bool, within seconds: Double = 5) throws {
        let deadline = Date().addingTimeInterval(seconds)
        while !done() {
            guard Date() < deadline else { return }
            try step()
        }
    }

    func establish() throws {
        try run(until: { phone.connection.isEstablished && mac?.connection.isEstablished == true })
        // Both ends' first read after the handshake hands out spare ids; one more round delivers them.
        try step()
        try step()
    }
}

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("Peering frames over one QUIC connection")
    struct QuicSessionTests {
        private func withNetwork(_ body: (SimulatedNetwork, SelfSignedIdentity, SelfSignedIdentity) throws -> Void) async throws {
            try await withTestEnds { client, mac in
                let network = try SimulatedNetwork(phone: QuicConfiguration(identity: client), mac: QuicConfiguration(identity: mac))
                try network.establish()
                try body(network, client, mac)
            }
        }

        private static func pin(of identity: SelfSignedIdentity) -> Data? {
            SecCertificateCreateWithData(nil, identity.certificateDER as CFData).flatMap(SPKI.bytes(of:))
        }

        @Test("each end learns the other's key in the form its pins are stored in")
        func peersPresentTheirPinnedKeys() async throws {
            try await withNetwork { network, client, mac in
                #expect(network.phone.peerPublicKey == Self.pin(of: mac))
                #expect(network.mac?.peerPublicKey == Self.pin(of: client))
            }
        }

        @Test("frames of every class arrive whole and in order, both ways")
        func framesArriveInOrder() async throws {
            try await withNetwork { network, _, _ in
                let sent = (0..<30).map { index -> Frame in
                    let kinds: [MessageKind] = [.command, .ping, .terminalRequest, .agentRequest, .clipboardContent]
                    return Frame(kind: kinds[index % kinds.count], payload: Data("frame \(index)".utf8))
                }
                for frame in sent { network.phone.send(frame) }
                network.mac?.send(Frame(kind: .pong, payload: Data("back".utf8)))
                try network.run(until: { network.arrived.mac.count == sent.count && network.arrived.phone.count == 1 })

                for kind in Set(sent.map(\.kind)) {
                    #expect(network.arrived.mac.filter { $0.kind == kind } == sent.filter { $0.kind == kind }, "\(kind)")
                }
                #expect(network.arrived.phone == [Frame(kind: .pong, payload: Data("back".utf8))])
            }
        }

        @Test("a picture larger than a datagram is cut, carried as datagrams and put back together")
        func aLargePictureTravelsAsDatagrams() async throws {
            try await withNetwork { network, _, _ in
                let picture = Frame(kind: .videoFrame, payload: Data((0..<40_000).map { UInt8(truncatingIfNeeded: $0 &* 7) }))
                network.mac?.send(picture)
                try network.run(until: { !network.arrived.phone.isEmpty })
                #expect(network.arrived.phone == [picture])
            }
        }

        @Test("a path ping and its answer travel as datagrams, on no stream")
        func pathPingsAreDatagrams() async throws {
            #expect(QuicStreamClass.of(Frame(kind: .pathPing, payload: Data())) == nil)
            #expect(QuicStreamClass.of(Frame(kind: .pathPong, payload: Data())) == nil)
            #expect(StreamRouting.stream(for: Frame(kind: .pathPong, payload: Data())) == nil)
            try await withNetwork { network, _, _ in
                let ping = Frame(kind: .pathPing, payload: Data("7".utf8))
                network.phone.send(ping)
                try network.run(until: { !network.arrived.mac.isEmpty })
                #expect(network.arrived.mac == [ping])
            }
        }

        @Test("a large file transfer does not hold back a command sent after it")
        func aTransferDoesNotDelayACommand() async throws {
            try await withNetwork { network, _, _ in
                let chunk = Data(#"{"writeChunk":{"bytes":""#.utf8) + Data(repeating: 0x41, count: 60_000) + Data(#""}}"#.utf8)
                for _ in 0..<60 { network.phone.send(Frame(kind: .terminalRequest, payload: chunk)) }
                let command = Frame(kind: .command, payload: Data("click".utf8))
                network.phone.send(command)
                try network.run(until: { network.arrived.mac.contains(command) })
                let transferDone = network.arrived.mac.filter { $0.kind == .terminalRequest }.count
                #expect(network.arrived.mac.contains(command))
                #expect(transferDone < 60, "the command arrived after \(transferDone) of 60 transfer chunks")
            }
        }

        @Test("a stream description is not held behind a large catalogue on the control stream")
        func aDescriptionIsNotHeldBehindTheCatalogue() async throws {
            try await withNetwork { network, _, _ in
                let catalogue = Frame(kind: .catalog, payload: Data(repeating: 0x43, count: 60_000))
                for _ in 0..<20 { network.mac?.send(catalogue) }
                let description = Frame(kind: .videoConfig, payload: Data("{}".utf8))
                network.mac?.send(description)
                try network.run(until: { network.arrived.phone.contains(description) })
                let catalogueFirst = network.arrived.phone.filter { $0.kind == .catalog }.count
                #expect(network.arrived.phone.contains(description))
                #expect(catalogueFirst < 20, "the description arrived after all \(catalogueFirst) catalogue frames")
            }
        }

        @Test("a pong is not held behind a queue of pictures waiting for the congestion window")
        func aPongIsNotHeldBehindPictures() async throws {
            try await withNetwork { network, _, _ in
                let picture = Frame(kind: .videoFrame, payload: Data(repeating: 0x55, count: 200_000))
                for _ in 0..<20 { network.mac?.send(picture) }
                let pong = Frame(kind: .pong, payload: Data("1".utf8))
                network.mac?.send(pong)
                try network.run(until: { network.arrived.phone.contains(pong) })
                let picturesFirst = network.arrived.phone.filter { $0.kind == .videoFrame }.count
                #expect(network.arrived.phone.contains(pong))
                #expect(picturesFirst < 3, "the pong arrived after \(picturesFirst) of 20 pictures")
            }
        }

        @Test("every frame still arrives in order when one packet in seven is lost")
        func lossIsRepaired() async throws {
            try await withNetwork { network, _, _ in
                network.lossEvery = 7
                let sent = (0..<200).map { Frame(kind: .terminalEvent, payload: Data("line \($0)".utf8)) }
                for frame in sent { network.phone.send(frame) }
                try network.run(until: { network.arrived.mac.count == sent.count }, within: 20)
                #expect(network.arrived.mac == sent)
            }
        }

        @Test("a new address for the phone keeps the session: no new handshake, frames keep flowing")
        func aNetworkChangeKeepsTheSession() async throws {
            try await withNetwork { network, _, _ in
                network.phoneAddress = QuicAddress.fixture("172.16.5.9:61000")
                let after = Frame(kind: .command, payload: Data("after the change".utf8))
                network.phone.send(after)
                try network.run(until: { network.arrived.mac.contains(after) })
                #expect(network.arrived.mac.contains(after))
                network.mac?.send(Frame(kind: .pong))
                try network.run(until: { network.arrived.phone.contains(Frame(kind: .pong)) })
                #expect(network.arrived.phone.contains(Frame(kind: .pong)))
            }
        }

        @Test("a phone that spent probes on two unreachable LAN addresses can still probe the punched one")
        func probesAThirdAddressAfterTwoDeadOnes() async throws {
            try await withNetwork { network, _, _ in
                let local = QuicAddress.fixture("10.0.0.2:40000")
                try network.run(until: { network.phone.connection.spareDestinationIDs >= 3 })
                #expect(network.phone.connection.probePath(local: local, peer: QuicAddress.fixture("192.168.1.20:51515")))
                #expect(network.phone.connection.probePath(local: local, peer: QuicAddress.fixture("10.235.0.2:51515")))
                #expect(network.phone.connection.probePath(local: local, peer: network.directAddress))
            }
        }

        @Test("probing an address quiche already knows spends no second id, so repeat rounds cannot run the spares out")
        func aRepeatProbeSpendsNoNewID() async throws {
            try await withNetwork { network, _, _ in
                let local = QuicAddress.fixture("10.0.0.2:40000")
                let dead = QuicAddress.fixture("192.168.1.20:51515")
                network.unreachable = [dead]
                try network.run(until: { network.phone.connection.spareDestinationIDs >= 3 })
                let spares = network.phone.connection.spareDestinationIDs
                #expect(network.phone.connection.probePath(local: local, peer: dead))
                try network.run(until: { false }, within: 0.3)
                #expect(network.phone.connection.probePath(local: local, peer: dead))
                #expect(network.phone.connection.spareDestinationIDs == spares - 1)
            }
        }

        @Test("the phone moves from the relay to the Mac's direct address once that path validates")
        func movesFromRelayToDirect() async throws {
            try await withNetwork { network, _, _ in
                let local = QuicAddress.fixture("10.0.0.2:40000")
                #expect(network.phone.connection.probePath(local: local, peer: network.directAddress))
                network.macAnswersFrom = network.directAddress
                try network.run(until: { network.phone.connection.isPathValidated(local: local, peer: network.directAddress) })
                #expect(network.phone.connection.isPathValidated(local: local, peer: network.directAddress))
                let sentOnRelay = network.phone.connection.pathSample?.sentBytes ?? 0
                #expect(network.phone.connection.migrate(local: local, peer: network.directAddress))
                // The measurements follow the move: the relay path's figures would set the bitrate for the new one.
                #expect((network.phone.connection.pathSample?.sentBytes ?? .max) < sentOnRelay)

                let after = Frame(kind: .command, payload: Data("direct".utf8))
                network.phone.send(after)
                try network.run(until: { network.arrived.mac.contains(after) })
                #expect(network.arrived.mac.contains(after))
                #expect(network.lastPhoneDestination == network.directAddress)
            }
        }

        @Test("a large transfer's completions arrive as quiche takes it, not all at once, and the backlog drains")
        func completionsFollowTheCongestionWindow() async throws {
            try await withNetwork { network, _, _ in
                let done = Counter()
                let chunk = Data(#"{"writeChunk":{"bytes":""#.utf8) + Data(repeating: 0x42, count: 60_000) + Data(#""}}"#.utf8)
                for _ in 0..<40 { network.phone.send(Frame(kind: .terminalRequest, payload: chunk)) { _ in done.add() } }
                #expect(done.value < 40, "only what the window allows is taken at once (\(done.value) of 40)")
                #expect(network.phone.unsentBytes > 0)
                try network.run(until: { done.value == 40 }, within: 10)
                #expect(done.value == 40)
                #expect(network.phone.unsentBytes == 0)
            }
        }

        @Test("every send is answered once when the connection ends, those still waiting with the failure")
        func waitingSendsFailWhenTheConnectionEnds() async throws {
            try await withNetwork { network, _, _ in
                let (failed, answers) = (Counter(), (0..<30).map { _ in Counter() })
                let chunk = Data(repeating: 0x43, count: 200_000)
                for answer in answers {
                    network.phone.send(Frame(kind: .clipboardContent, payload: chunk)) { if $0 != nil { failed.add() }; answer.add() }
                }
                network.phone.failWaiting(QuicFrameLink.Closed())
                #expect(failed.value > 0)
                #expect(answers.map(\.value) == Array(repeating: 1, count: 30))
                #expect(network.phone.unsentBytes == 0)
            }
        }
    }
}

final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    func add() { lock.withLock { count += 1 } }
    var value: Int { lock.withLock { count } }
}
