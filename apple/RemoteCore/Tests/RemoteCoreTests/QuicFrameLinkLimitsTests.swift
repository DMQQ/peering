import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("What a frame link refuses to hold, and how it ends")
    struct QuicFrameLinkLimitsTests {
        /// The reason the peer gave for closing, once it has.
        private final class Reasons: @unchecked Sendable {
            private let lock = NSLock()
            private var _all: [String?] = []
            var all: [String?] { lock.withLock { _all } }
            func add(_ reason: String?) { lock.withLock { _all.append(reason) } }
        }

        /// What each send's completion was told.
        private final class Outcomes: @unchecked Sendable {
            /// Guards `_all`.
            private let lock = NSLock()
            private var _all: [(any Error)?] = []
            var all: [(any Error)?] { lock.withLock { _all } }
            func add(_ error: (any Error)?) { lock.withLock { _all.append(error) } }
        }

        /// A listener whose accepted link is never given a frame handler, so everything the phone sends is held.
        private static func listenerHoldingFrames(_ identity: SelfSignedIdentity) throws -> (QuicListener, LinkBox) {
            let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: identity), label: "test.listener")
            let links = LinkBox()
            listener.onLink = { link, _ in links.link = link }
            return (listener, links)
        }

        private static func phone(_ identity: SelfSignedIdentity, to listener: QuicListener) throws -> (link: QuicFrameLink, reasons: Reasons) {
            let link = try QuicFrameLink.dial(try #require(QuicAddress(host: "127.0.0.1", port: listener.localPort)), relay: nil, configuration: QuicConfiguration(identity: identity), label: "test.phone")
            let reasons = Reasons()
            link.onClose = { reasons.add($0) }
            return (link, reasons)
        }

        @Test("a consumer that takes no frames has the link closed after 64 of them")
        func tooManyFramesBeforeAHandlerCloseTheLink() async throws {
            try await withTestEnds { client, mac in
                let (listener, _) = try Self.listenerHoldingFrames(mac)
                defer { listener.cancel() }
                let (phone, reasons) = try Self.phone(client, to: listener)
                defer { phone.close() }
                for index in 0...QuicFrameLink.undeliveredLimit.frames {
                    phone.send(Frame(kind: .command, payload: Data("frame \(index)".utf8)))
                }
                #expect(await loopbackEventually { reasons.all.contains { $0?.contains("too much before the hello") == true } })
            }
        }

        @Test("a consumer that takes no frames has the link closed after 256 KiB of them")
        func tooManyBytesBeforeAHandlerCloseTheLink() async throws {
            try await withTestEnds { client, mac in
                let (listener, links) = try Self.listenerHoldingFrames(mac)
                defer { listener.cancel() }
                let (phone, reasons) = try Self.phone(client, to: listener)
                defer { phone.close() }
                let slice = Int(FrameDecoder.unprovenPeerFrameLimit) - 1
                for _ in 0...(QuicFrameLink.undeliveredLimit.bytes / slice) {
                    phone.send(Frame(kind: .command, payload: Data(repeating: 0x41, count: slice)))
                }
                #expect(await loopbackEventually { reasons.all.contains { $0?.contains("too much before the hello") == true } })
                #expect(links.link != nil)
            }
        }

        @Test("a frame over the stream limit closes the link as an unreadable stream")
        func anOversizedFrameClosesTheLink() async throws {
            try await withTestEnds { client, mac in
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                defer { listener.cancel() }
                let delivered = Counter()
                listener.onLink = { link, _ in
                    link.limitFrames(to: 100)
                    link.onFrame = { _ in delivered.add() }
                }
                let (phone, reasons) = try Self.phone(client, to: listener)
                defer { phone.close() }
                phone.send(Frame(kind: .command, payload: Data(repeating: 0x42, count: 200)))
                #expect(await loopbackEventually { reasons.all.contains { $0?.contains("unreadable stream") == true } })
                #expect(delivered.value == 0)
            }
        }

        @Test("bytes cut across a frame's edge are held until the frame is whole, and answered at once when nothing is whole")
        func sendingBytesThatSplitAFrame() async throws {
            try await withTestEnds { client, mac in
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                defer { listener.cancel() }
                let received = Received()
                listener.onLink = { link, _ in link.onFrame = { received.add($0) } }
                let (phone, _) = try Self.phone(client, to: listener)
                defer { phone.close() }
                let frame = Frame(kind: .command, payload: Data("split in two".utf8))
                let bytes = FrameEncoder.encode(frame)
                let completions = Counter()

                phone.send(bytes: bytes.prefix(3), completion: { _ in completions.add() })
                #expect(completions.value == 1, "nothing whole yet, so nothing to wait for")
                phone.send(bytes: bytes.dropFirst(3), completion: { _ in completions.add() })
                #expect(await received.wait { $0 == [frame] })
                #expect(await loopbackEventually { completions.value == 2 })
                #expect(phone.unsentBytes == 0)
            }
        }

        @Test("bytes that are not frames fail the send and close the link, and nothing sent after them is reported taken")
        func sendingBytesThatAreNotFrames() async throws {
            try await withTestEnds { client, mac in
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                defer { listener.cancel() }
                let (phone, reasons) = try Self.phone(client, to: listener)
                defer { phone.close() }
                let outcomes = Outcomes()
                let zeroLength = Data([0, 0, 0, 0, MessageKind.command.rawValue])

                phone.send(bytes: zeroLength, completion: { outcomes.add($0) })
                #expect(outcomes.all.count == 1)
                #expect(outcomes.all.first.flatMap { $0 } as? FramingError == .zeroLengthFrame, "a send that framed nothing was reported taken")
                #expect(await loopbackEventually { !reasons.all.isEmpty }, "a link that can frame nothing more was left open")

                phone.send(bytes: FrameEncoder.encode(Frame(kind: .command, payload: Data("after".utf8))), completion: { outcomes.add($0) })
                #expect(outcomes.all.count == 2)
                #expect(outcomes.all.last.flatMap { $0 } != nil, "a send after the framing broke was reported taken")
            }
        }

        @Test("a close with bytes still unsent ends at its deadline instead of waiting for them")
        func theDrainStopsAtItsDeadline() async throws {
            try await withTestEnds { client, mac in
                let relay = try TokenRelay()
                defer { relay.stop() }
                let relayAddress = try #require(QuicAddress(host: "127.0.0.1", port: relay.port))
                let macLink = try QuicFrameLink.listen(port: 0, relay: .init(address: relayAddress, token: TokenRelay.token(1)), configuration: QuicConfiguration(identity: mac), label: "test.mac")
                defer { macLink.close() }
                let phone = try QuicFrameLink.dial(relayAddress, relay: .init(address: relayAddress, token: TokenRelay.token(0)), configuration: QuicConfiguration(identity: client), label: "test.phone")
                let reasons = Reasons()
                phone.onClose = { reasons.add($0) }
                let received = Received()
                phone.onFrame = { received.add($0) }
                macLink.onFrame = { [weak macLink] frame in macLink?.send(frame) }
                let hello = Frame(kind: .command, payload: Data("hello".utf8))
                phone.send(hello)
                #expect(await received.wait { $0.contains(hello) })

                relay.dropping = true
                for _ in 0..<8 { phone.send(Frame(kind: .command, payload: Data(repeating: 0x43, count: 1_000_000))) }
                let session = try #require(phone.lock.withLock { phone.session })
                #expect(await loopbackEventually { session.unsentBytes > 0 }, "the path is dead, so quiche's window fills and bytes wait")

                phone.carrier.queue.async {
                    phone.drainThenClose(session, reason: "test deadline", deadline: .now + .milliseconds(100), graceUntil: nil)
                }
                #expect(await loopbackEventually(seconds: 2) { !reasons.all.isEmpty }, "closed long before the three second drain limit")
            }
        }

        @Test("handlers read back what was set, and a connected link reports its path and that nothing is waiting")
        func gettersAndPathSample() async throws {
            try await withTestEnds { client, mac in
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                defer { listener.cancel() }
                listener.onLink = { link, _ in link.onFrame = { [weak link] frame in link?.send(frame) } }
                let (phone, _) = try Self.phone(client, to: listener)
                defer { phone.close() }
                #expect(phone.onFrame == nil)
                phone.onFrame = { _ in }
                phone.onEstablished = {}
                #expect(phone.onFrame != nil)
                #expect(phone.onEstablished != nil)
                #expect(phone.onClose != nil)
                let established = Counter()
                phone.onFrame = { _ in established.add() }
                phone.send(Frame(kind: .ping, payload: Data("hi".utf8)))
                #expect(await loopbackEventually { established.value > 0 })
                #expect(phone.isEstablished)
                #expect(phone.pathSample != nil)
                #expect(phone.datagramBacklogBytes == 0)
                #expect(phone.peerPublicKey != nil)
            }
        }
    }
}
