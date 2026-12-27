import Foundation
import Testing

@testable import RemoteCore

/// The link a listener handed over, held weakly, so a test can ask whether anything still owns it.
private final class HandedLink: @unchecked Sendable {
    /// Guards `handed` and `held`.
    private let lock = NSLock()
    private var handed = 0
    private weak var held: QuicFrameLink?

    var count: Int { lock.withLock { handed } }
    var link: QuicFrameLink? { lock.withLock { held } }

    func keep(_ link: QuicFrameLink) {
        lock.withLock {
            handed += 1
            held = link
        }
    }
}

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("How a QUIC dial that ends is reported")
    struct QuicDialEndings {
        private typealias Failure = ClientConnection.Failure

        @Test(arguments: [
            (QuicConnection.Ending.idleTimeout, ClientConnection.Failure.network(.connectionLost)),
            (.peer(isApplication: true, code: 0, reason: "refused"), .hostClosed),
            (.unrecorded, .hostClosed),
            (.peer(isApplication: false, code: 0x178, reason: ""), .versionMismatch),
            (.peer(isApplication: false, code: 0x0a, reason: ""), .network(.failed)),
            (.local(isApplication: false, code: 0x12a, reason: ""), .network(.failed)),
            (.local(isApplication: true, code: 0, reason: "unreadable stream"), .malformed("The Mac sent something this app could not read.")),
            (.local(isApplication: true, code: 0, reason: "too much before the hello"), .malformed("The Mac sent something this app could not read.")),
            (.local(isApplication: true, code: 0, reason: "unframed bytes to send"), .transport("The connection was closed from this end (unframed bytes to send).")),
        ])
        func anEndingIsReportedAsWhatItWas(ending: QuicConnection.Ending, failure: ClientConnection.Failure) {
            #expect(Failure(ending) == failure)
        }

        @Test func onlyTheMacsOwnCloseCountsAsTheMacClosing() {
            #expect(ClientSession.FailureReason(Failure(.idleTimeout)) == .transport)
            #expect(ClientSession.FailureCause(Failure(.idleTimeout)) == .network(.connectionLost))
            #expect(ClientSession.FailureReason(Failure(.peer(isApplication: true, code: 0, reason: ""))) == .hostClosed)
            #expect(ClientSession.FailureReason(Failure.versionMismatch) == .protocolMismatch)
        }

        @Test func aDialThatIsRefusedLeavesNoTimerWaiting() async throws {
            try await withTestEnds { client, macIdentity in
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: macIdentity, applicationProtocol: "peering/0"), label: "test.other-version")
                defer { listener.cancel() }
                let connection = ClientConnection(label: "test.refused-dial")
                defer { connection.cancel() }
                let address = try #require(QuicAddress(host: "127.0.0.1", port: listener.localPort))

                await #expect(throws: Failure.versionMismatch) {
                    try await connection.connectQuic(to: address, relay: nil, identity: client, pinnedServerKey: nil, timeout: 30)
                }

                #expect(connection.lock.withLock { connection.timeoutTask == nil }, "the dial ended and its timer was left to sleep out the wait")
            }
        }

        @Test("a hello for another protocol version is answered with the reason, on its first packet")
        func aRefusedHelloIsAnswered() async throws {
            try await withTestEnds { client, macIdentity in
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: macIdentity, applicationProtocol: "peering/0"), label: "test.other-version")
                defer { listener.cancel() }
                let spy = try LoopbackSpy()
                defer { spy.close() }
                let mac = try #require(QuicAddress(host: "127.0.0.1", port: listener.localPort))
                // One hello and no more: a dial that keeps trying is answered in the end by accident, when a later probe opens a connection that the hello after it then closes.
                let dialer = try QuicConnection.connect(local: spy.address, peer: mac, configuration: QuicConfiguration(identity: client))
                for packet in dialer.outgoing() { spy.send(packet.bytes, to: mac) }

                let answer = try #require(spy.receive(), "the listener dropped the hello without saying why")
                dialer.receive(answer.bytes, from: mac, to: spy.address)

                #expect(dialer.ending.isProtocolRefusal, "the answer was \(dialer.ending)")
                #expect(listener.queue.sync { listener.entries.isEmpty })
            }
        }

        @Test func aRefusedHelloLeavesNoLinkBehind() async throws {
            try await withTestEnds { client, macIdentity in
                let handed = HandedLink()
                let closes = Counter()
                // Held as the Mac holds a link with no session yet: by the link's own callback.
                let listener = try QuicListener(
                    port: 0, configuration: QuicConfiguration(identity: macIdentity, applicationProtocol: "peering/0"), label: "test.other-version",
                    handlers: QuicListener.Handlers(onLink: { link, _ in
                        handed.keep(link)
                        link.onEstablished = { [link] in link.onEstablished = nil }
                        link.onClose = { _ in closes.add() }
                    })
                )
                defer { listener.cancel() }
                let spy = try LoopbackSpy()
                defer { spy.close() }
                let mac = try #require(QuicAddress(host: "127.0.0.1", port: listener.localPort))
                let dialer = try QuicConnection.connect(local: spy.address, peer: mac, configuration: QuicConfiguration(identity: client))
                for packet in dialer.outgoing() { spy.send(packet.bytes, to: mac) }
                try #require(spy.waitUntilRead(by: mac), "the listener never read the hello")

                #expect(handed.count == 1)
                #expect(closes.value == 1, "the link of a refused hello was never told it closed")
                #expect(await loopbackEventually(seconds: 2) { handed.link == nil }, "the link of a refused hello is still held by its own callback")
            }
        }

        @Test func handlersGivenAtTheDialHearTheHandshakeAndTheFirstFrames() async throws {
            try await withTestEnds { client, macIdentity in
                let accepted = Counter()
                let listener = try QuicListener(
                    port: 0, configuration: QuicConfiguration(identity: macIdentity), label: "test.listener",
                    handlers: QuicListener.Handlers(onLink: { link, _ in
                        accepted.add()
                        link.send(Frame(kind: .pong))
                    })
                )
                defer { listener.cancel() }
                let established = Counter()
                let frames = Counter()
                let phone = try QuicFrameLink.dial(
                    try #require(QuicAddress(host: "127.0.0.1", port: listener.localPort)), relay: nil, configuration: client.quicConfiguration(), label: "test.phone",
                    handlers: QuicFrameLink.Handlers(
                        onFrame: { _ in frames.add() },
                        onEstablished: { link in if link.peerPublicKey == macIdentity.publicKeyBytes { established.add() } }
                    )
                )
                defer { phone.close() }

                #expect(await loopbackEventually { frames.value == 1 }, "the Mac's first frame was not delivered")
                #expect(established.value == 1)
            }
        }

        @Test func aMacOnAnotherProtocolVersionIsReportedAsAVersionMismatch() async throws {
            let pins = TestPins()
            defer { pins.destroy() }
            try await withTestEnds { client, macIdentity in
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: macIdentity, applicationProtocol: "peering/0"), label: "test.other-version")
                defer { listener.cancel() }
                let log = SessionLog()
                let session = ClientSession(identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store, onEvent: { log.record($0) })
                defer { session.disconnect() }

                await session.connect(to: .address(host: "127.0.0.1", port: listener.localPort), timeout: 8)

                #expect(session.failureReason == .protocolMismatch, "a Mac on another version was reported as \(String(describing: session.failureReason)): \(log.phases)")
                #expect(session.failureCause == .relayVersionMismatch(host: nil, client: Int(ProtocolInfo.version)))
            }
        }
    }
}
