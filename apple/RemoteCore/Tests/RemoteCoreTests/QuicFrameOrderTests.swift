import Foundation
import Testing

@testable import RemoteCore

extension QuicFrameLink {
    /// Queues `frames` before any packet leaves, so the first of them share a packet and the peer finds them in one read. From the carrier's queue: its flush runs on that queue, behind this.
    func sendInOneRead(_ frames: [Frame]) {
        carrier.queue.async { [self] in
            for frame in frames { send(frame) }
        }
    }
}

/// Frames in the order a handler was given them.
final class FrameTape: @unchecked Sendable {
    /// Guards `frames`.
    private let lock = NSLock()
    private var frames: [Frame] = []

    var all: [Frame] { lock.withLock { frames } }
    func add(_ frame: Frame) { lock.withLock { frames.append(frame) } }
}

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("The order frames of one read are handed over in, and what ends a read")
    struct QuicFrameOrderTests {
        private static let limit = FrameDecoder.unprovenPeerFrameLimit
        private static var macControlStream: UInt64 { QuicStreamClass.control.streamID(sentByClient: false) }
        private static let hello = Frame(kind: .serverHello, payload: Data("hello".utf8))
        private static let large = Frame(kind: .wallpaper, payload: Data(repeating: 0x57, count: Int(limit) * 4))

        private func withNetwork(_ body: (SimulatedNetwork, QuicSession) throws -> Void) async throws {
            try await withTestEnds { client, mac in
                let network = try SimulatedNetwork(phone: QuicConfiguration(identity: client), mac: QuicConfiguration(identity: mac))
                try network.establish()
                try body(network, try #require(network.mac))
            }
        }

        @Test("frames of one stream that arrive in one read are handed over in the order sent")
        func oneReadKeepsTheOrderSent() async throws {
            try await withNetwork { network, mac in
                let sent = (0..<6).map { Frame(kind: .textFocus, payload: Data("frame \($0)".utf8)) }
                for frame in sent { mac.send(frame) }
                try network.step()
                #expect(network.arrived.phone == sent)
            }
        }

        @Test("a read's stream frames are handed over ahead of its datagrams")
        func streamsComeAheadOfDatagrams() async throws {
            try await withNetwork { network, mac in
                let datagram = Frame(kind: .pathPong, payload: Data("7".utf8))
                let onStream = Frame(kind: .textFocus, payload: Data("on a stream".utf8))
                mac.send(datagram)
                mac.send(onStream)
                try network.step()
                #expect(network.arrived.phone == [onStream, datagram])
            }
        }

        @Test("a kind this build has no name for is stepped over inside one read, and the frames either side keep their order")
        func anUnknownKindInsideARead() async throws {
            try await withNetwork { network, mac in
                let before = Frame(kind: .textFocus, payload: Data("before".utf8))
                let after = Frame(kind: .fieldState, payload: Data("after".utf8))
                let bytes = FrameEncoder.encode(before) + wireFrame(rawKind: 0x7E, payload: Data([1, 2, 3])) + FrameEncoder.encode(after)
                _ = mac.connection.send(bytes, onStream: Self.macControlStream)
                try network.step()
                #expect(network.arrived.phone == [before, after])
            }
        }

        @Test("bytes that are not frames end the read, with the frames ahead of them handed over and nothing behind them")
        func bytesThatAreNotFramesEndTheRead() async throws {
            try await withNetwork { network, mac in
                let ahead = Frame(kind: .textFocus, payload: Data("ahead".utf8))
                let behind = Frame(kind: .textFocus, payload: Data("behind".utf8))
                let zeroLength = Data([0, 0, 0, 0, MessageKind.textFocus.rawValue])
                _ = mac.connection.send(FrameEncoder.encode(ahead) + zeroLength + FrameEncoder.encode(behind), onStream: Self.macControlStream)
                #expect(throws: FramingError.zeroLengthFrame) { try network.step() }
                #expect(network.arrived.phone == [ahead])
            }
        }

        @Test("a frame over the limit behind a small one in the same read is refused while the limit stands")
        func anOverLimitFrameBehindASmallOne() async throws {
            try await withNetwork { network, mac in
                network.phone.frameLimit = Self.limit
                mac.send(Self.hello)
                mac.send(Self.large)
                #expect(throws: FramingError.frameTooLarge(declared: UInt32(Self.large.payload.count + 1))) { try network.step() }
                #expect(network.arrived.phone == [Self.hello])
            }
        }

        private static func liftAtTheHello(_ network: SimulatedNetwork) {
            network.phone.frameLimit = limit
            network.onPhoneFrame = { [phone = network.phone] frame in
                if frame.kind == .serverHello { phone.frameLimit = FrameDecoder.maxFrameLength }
            }
        }

        @Test("a limit lifted as the hello is handed over no longer binds the frame behind it in the same read")
        func aLimitLiftedAtTheHello() async throws {
            try await withNetwork { network, mac in
                Self.liftAtTheHello(network)
                mac.send(Self.hello)
                mac.send(Self.large)
                try network.run(until: { network.arrived.phone.count == 2 })
                #expect(network.arrived.phone == [Self.hello, Self.large])
            }
        }

        @Test("a limit lowered as one frame is handed over binds the frame behind it in the same read")
        func aLimitLoweredByOneFrameBindsTheNext() async throws {
            try await withNetwork { network, mac in
                network.onPhoneFrame = { [phone = network.phone] _ in phone.frameLimit = 16 }
                mac.send(Self.hello)
                mac.send(Frame(kind: .textFocus, payload: Data(repeating: 0x41, count: 100)))
                #expect(throws: FramingError.frameTooLarge(declared: 101)) { try network.step() }
                #expect(network.arrived.phone == [Self.hello])
            }
        }

        @Test("the control stream is read first, so a limit its hello lifts also frees what the same read carries on another stream")
        func theControlStreamIsReadFirst() async throws {
            try await withNetwork { network, mac in
                Self.liftAtTheHello(network)
                let onTheAgentStream = FrameEncoder.encode(Frame(kind: .agentEvent, payload: Self.large.payload)).prefix(64)
                _ = mac.connection.send(onTheAgentStream, onStream: QuicStreamClass.agent.streamID(sentByClient: false))
                _ = mac.connection.send(FrameEncoder.encode(Self.hello), onStream: Self.macControlStream)
                try network.step()
                #expect(network.arrived.phone == [Self.hello])
            }
        }

        @Test("a limit that one frame's handler lifts no longer binds the frame behind it in the same read")
        func aLimitLiftedByOneFrameFreesTheNext() async throws {
            try await withTestEnds { client, mac in
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                defer { listener.cancel() }
                let links = LinkBox()
                listener.onLink = { link, _ in links.link = link }
                let phone = try QuicFrameLink.dial(try #require(QuicAddress(host: "127.0.0.1", port: listener.localPort)), relay: nil, configuration: QuicConfiguration(identity: client), label: "test.phone")
                defer { phone.close() }
                let tape = FrameTape()
                let closed = Counter()
                phone.limitFrames(to: Self.limit)
                phone.onClose = { _ in closed.add() }
                phone.onFrame = { [weak phone] frame in
                    tape.add(frame)
                    if frame.kind == .serverHello { phone?.limitFrames(to: nil) }
                }
                try #require(await loopbackEventually { links.link?.isEstablished == true }, "the phone never connected")

                links.link?.sendInOneRead([Self.hello, Self.large])
                #expect(await loopbackEventually { tape.all.count == 2 || closed.value > 0 })
                #expect(tape.all == [Self.hello, Self.large])
                #expect(closed.value == 0, "the link closed on a frame its limit no longer refused")
            }
        }

        /// A Mac's link holding the first two of three frames, nothing listening to it yet.
        private func withTwoFramesHeld(_ body: (_ mac: QuicFrameLink, _ phone: QuicFrameLink, _ frames: [Frame]) async throws -> Void) async throws {
            try await withTestEnds { client, mac in
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                defer { listener.cancel() }
                let links = LinkBox()
                listener.onLink = { link, _ in links.link = link }
                let phone = try QuicFrameLink.dial(try #require(QuicAddress(host: "127.0.0.1", port: listener.localPort)), relay: nil, configuration: QuicConfiguration(identity: client), label: "test.phone")
                defer { phone.close() }
                let frames = (0..<3).map { Frame(kind: .command, payload: Data("frame \($0)".utf8)) }
                phone.send(frames[0])
                phone.send(frames[1])
                try #require(await loopbackEventually { links.link.map { link in link.lock.withLock { link.undelivered.count } } == 2 }, "the Mac never held the two frames")
                try await body(try #require(links.link), phone, frames)
            }
        }

        @Test("frames a link held before anything listened are handed over in the order they arrived, ahead of later ones")
        func heldFramesComeFirst() async throws {
            try await withTwoFramesHeld { mac, phone, frames in
                let tape = FrameTape()
                mac.onFrame = { tape.add($0) }
                phone.send(frames[2])
                #expect(await loopbackEventually { tape.all.count == 3 })
                #expect(tape.all == frames)
            }
        }

        @Test("a frame that arrives after a listener is set, and before the held frames were handed to it, still comes behind them")
        func heldFramesComeAheadOfAFrameAlreadyOnTheQueue() async throws {
            try await withTwoFramesHeld { mac, _, frames in
                let tape = FrameTape()
                mac.carrier.queue.async {
                    mac.onFrame = { tape.add($0) }
                    mac.handOver(frames[2])
                }
                #expect(await loopbackEventually { tape.all.count == 3 })
                #expect(tape.all == frames)
            }
        }

        @Test("a frame over the limit closes the link with what earlier reads carried handed over and nothing behind it")
        func anOverLimitFrameClosesBehindWhatCameBefore() async throws {
            try await withTestEnds { client, mac in
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                defer { listener.cancel() }
                let tape = FrameTape()
                let closed = Counter()
                listener.onLink = { link, _ in
                    link.limitFrames(to: 100)
                    link.onFrame = { tape.add($0) }
                    link.onClose = { _ in closed.add() }
                }
                let phone = try QuicFrameLink.dial(try #require(QuicAddress(host: "127.0.0.1", port: listener.localPort)), relay: nil, configuration: QuicConfiguration(identity: client), label: "test.phone")
                defer { phone.close() }
                let ahead = Frame(kind: .command, payload: Data("ahead".utf8))
                phone.send(ahead)
                try #require(await loopbackEventually { tape.all == [ahead] })

                phone.sendInOneRead([Frame(kind: .command, payload: Data(repeating: 0x42, count: 200)), Frame(kind: .command, payload: Data("behind".utf8))])
                #expect(await loopbackEventually { closed.value == 1 }, "the link stayed open over a frame past its limit")
                #expect(tape.all == [ahead])
            }
        }
    }
}
