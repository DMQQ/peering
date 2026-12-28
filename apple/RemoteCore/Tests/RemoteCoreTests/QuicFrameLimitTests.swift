import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    @Suite("The size of frame a QUIC peer may make the Mac buffer")
    struct QuicFrameLimitTests {
        private static let limit = FrameDecoder.unprovenPeerFrameLimit
        private static var controlStream: UInt64 { QuicStreamClass.control.streamID(sentByClient: true) }

        /// The first bytes of a frame that declares `declared` bytes, with none of the body.
        private static func header(declaring declared: UInt32) -> Data {
            Data([UInt8(declared >> 24), UInt8(truncatingIfNeeded: declared >> 16), UInt8(truncatingIfNeeded: declared >> 8), UInt8(truncatingIfNeeded: declared)])
        }

        private func withNetwork(_ body: (SimulatedNetwork) throws -> Void) async throws {
            try await withTestEnds { client, mac in
                let network = try SimulatedNetwork(phone: QuicConfiguration(identity: client), mac: QuicConfiguration(identity: mac))
                try network.establish()
                try body(network)
            }
        }

        @Test("a stream that declares more than the limit is refused on the header, before the body")
        func headerAloneIsRefused() async throws {
            try await withNetwork { network in
                let mac = try #require(network.mac)
                mac.frameLimit = Self.limit
                _ = network.phone.connection.send(Self.header(declaring: Self.limit + 1) + Data([UInt8(MessageKind.command.rawValue)]), onStream: Self.controlStream)
                #expect(throws: FramingError.self) { try network.run(until: { false }, within: 1) }
            }
        }

        @Test("a frame over the limit is taken once the limit is lifted")
        func liftedLimitTakesLargeFrames() async throws {
            try await withNetwork { network in
                let mac = try #require(network.mac)
                mac.frameLimit = Self.limit
                mac.frameLimit = FrameDecoder.maxFrameLength
                let big = Frame(kind: .clipboardContent, payload: Data(repeating: 0x41, count: Int(Self.limit) * 2))
                network.phone.send(big)
                try network.run(until: { !network.arrived.mac.isEmpty })
                #expect(network.arrived.mac == [big])
            }
        }

        @Test("lowering the limit applies to a stream whose decoder already exists")
        func loweringReachesOpenStreams() async throws {
            try await withNetwork { network in
                let mac = try #require(network.mac)
                let small = Frame(kind: .command, payload: Data("hello".utf8))
                network.phone.send(small)
                try network.run(until: { !network.arrived.mac.isEmpty })
                #expect(network.arrived.mac == [small])

                mac.frameLimit = Self.limit
                network.phone.send(Frame(kind: .command, payload: Data(repeating: 0x42, count: Int(Self.limit) + 1)))
                #expect(throws: FramingError.self) { try network.run(until: { false }, within: 1) }
            }
        }

        @Test("a link a listener accepted is limited before anything asks")
        func acceptedLinksStartLimited() async throws {
            try await withTestEnds { client, mac in
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                defer { listener.cancel() }
                let delivered = Counter()
                let acceptedClosed = Counter()
                listener.onLink = { link, _ in
                    link.onClose = { _ in acceptedClosed.add() }
                    link.onFrame = { _ in delivered.add() }
                }
                let phone = try QuicFrameLink.dial(QuicAddress(host: "127.0.0.1", port: listener.localPort)!, relay: nil, configuration: QuicConfiguration(identity: client), label: "test.phone")
                defer { phone.close() }
                phone.send(Frame(kind: .command, payload: Data(repeating: 0x43, count: Int(Self.limit) + 1)))
                #expect(await Arrivals().wait(seconds: 5) { _ in acceptedClosed.value == 1 }, "the accepted link buffered a frame over the limit")
                #expect(delivered.value == 0)
            }
        }

        @Test("a link dialled with a limit refuses a frame over it, with no one having to ask after the dial")
        func aLinkDialledWithALimit() async throws {
            try await withTestEnds { client, mac in
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                defer { listener.cancel() }
                listener.onLink = { link, _ in
                    link.onFrame = { [weak link] _ in link?.send(Frame(kind: .command, payload: Data(repeating: 0x45, count: Int(Self.limit) + 1))) }
                }
                let delivered = Counter()
                let closed = Counter()
                let phone = try QuicFrameLink.dial(
                    try #require(QuicAddress(host: "127.0.0.1", port: listener.localPort)), relay: nil, configuration: QuicConfiguration(identity: client), label: "test.phone",
                    handlers: QuicFrameLink.Handlers(onFrame: { _ in delivered.add() }, onEnded: { _ in closed.add() }), frameLimit: Self.limit
                )
                defer { phone.close() }
                phone.send(Frame(kind: .ping, payload: Data("hi".utf8)))
                #expect(await Arrivals().wait(seconds: 5) { _ in closed.value == 1 }, "the dialled link buffered a frame over its limit")
                #expect(delivered.value == 0)
            }
        }

        @Test("a dialled link takes a frame over the unproven limit")
        func dialledLinksAreNotLimited() async throws {
            try await withTestEnds { client, mac in
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                defer { listener.cancel() }
                let big = Frame(kind: .command, payload: Data(repeating: 0x44, count: Int(Self.limit) + 1))
                listener.onLink = { link, _ in
                    link.limitFrames(to: nil)
                    link.onFrame = { [weak link] _ in link?.send(big) }
                }
                let phone = try QuicFrameLink.dial(QuicAddress(host: "127.0.0.1", port: listener.localPort)!, relay: nil, configuration: QuicConfiguration(identity: client), label: "test.phone")
                defer { phone.close() }
                let received = Received()
                phone.onFrame = { received.add($0) }
                phone.send(Frame(kind: .ping, payload: Data("hi".utf8)))
                #expect(await received.wait { $0.contains(big) }, "the dialled link refused a large frame")
            }
        }
    }
}
