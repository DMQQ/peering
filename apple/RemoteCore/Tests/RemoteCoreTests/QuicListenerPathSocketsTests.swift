import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("What a Mac's path mover can do through its listener")
    struct QuicListenerPathSocketsTests {
        /// What the mover's closure saw, read after it ran on the listener's queue.
        private final class Observed: @unchecked Sendable {
            private let lock = NSLock()
            private var _relay: QuicAddress?
            private var _heardAnything = false
            var relay: QuicAddress? { lock.withLock { _relay } }
            var heardAnything: Bool { lock.withLock { _heardAnything } }

            func record(_ context: QuicFrameLink.PathContext) {
                lock.withLock {
                    _relay = context.relay
                    _heardAnything = context.silence != nil
                }
            }
        }

        private static func acceptedLink(by listener: QuicListener) -> LinkBox {
            let links = LinkBox()
            listener.onLink = { link, _ in
                links.link = link
                link.onFrame = { [weak link] frame in link?.send(frame) }
            }
            return links
        }

        private static func establish(_ identity: SelfSignedIdentity, to address: QuicAddress) async throws -> QuicFrameLink {
            let phone = try QuicFrameLink.dial(address, relay: nil, configuration: QuicConfiguration(identity: identity), label: "test.phone")
            let received = Received()
            phone.onFrame = { received.add($0) }
            let hello = Frame(kind: .command, payload: Data("hello".utf8))
            phone.send(hello)
            #expect(await received.wait { $0.contains(hello) })
            return phone
        }

        /// Runs `work` on the listener's queue as the Mac's mover would, and returns once it has.
        private static func onPath(of link: QuicFrameLink, _ work: @escaping @Sendable (QuicFrameLink.PathContext) -> Void) async {
            await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
                link.onPath { context in
                    if let context { work(context) }
                    done.resume()
                }
            }
        }

        @Test("a connection through a relay port reports that relay, knocks through that port, and renews its route")
        func aMoverUsesTheConnectionsPort() async throws {
            try await withTestEnds { client, mac in
                let relay = try LoopbackSpy()
                let target = try LoopbackSpy()
                defer { relay.close(); target.close() }
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                defer { listener.cancel() }
                let links = Self.acceptedLink(by: listener)
                let route = QuicEndpoint.RelayRoute(address: relay.address, token: Data(repeating: 4, count: 16))
                try listener.attachRelay(route)
                #expect(await loopbackEventually { listener.portDescriptors.count == 1 })
                let descriptor = try #require(listener.portDescriptors.first)
                let portAddress = try #require(loopbackAddress(ofSocket: descriptor))
                #expect(relay.receive()?.bytes == route.token, "the bind sent when the port was attached")
                let phone = try await Self.establish(client, to: portAddress)
                defer { phone.close() }
                let macLink = try #require(links.link)

                let observed = Observed()
                let knocked = target.address
                let abroad = QuicAddress.fixture("2001:db8::7:4000")
                listener.queue.sync { _ = listener.entries.values.first?.replyVia[abroad] = descriptor }
                await Self.onPath(of: macLink) { context in
                    observed.record(context)
                    context.knock(knocked)
                    context.knock(abroad)
                    context.refreshRelayBinding()
                }

                #expect(observed.relay == relay.address)
                #expect(observed.heardAnything)
                let knock = try #require(target.receive())
                #expect(knock.bytes == Data([0]))
                #expect(knock.from.port == portAddress.port, "an IPv4 knock leaves through the relay port")
                #expect(relay.receive()?.bytes == route.token, "the route is bound again on request")
                let remembered = listener.queue.sync { listener.entries.values.first.map { ($0.replyVia[target.address], $0.replyVia[abroad]) } }
                #expect(remembered?.0 == descriptor, "the reply to the knocked address goes back through the port")
                #expect(remembered?.1 == nil, "a native IPv6 knock leaves the listener's own socket and its replies come back on it")
            }
        }

        @Test("a connection on the LAN has no relay and its IPv4 knocks go nowhere")
        func aLANConnectionHasNoRelayToKnockThrough() async throws {
            try await withTestEnds { client, mac in
                let target = try LoopbackSpy()
                defer { target.close() }
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                defer { listener.cancel() }
                let links = Self.acceptedLink(by: listener)
                let phone = try await Self.establish(client, to: try #require(QuicAddress(host: "127.0.0.1", port: listener.localPort)))
                defer { phone.close() }
                let macLink = try #require(links.link)

                let observed = Observed()
                let knocked = target.address
                await Self.onPath(of: macLink) { context in
                    observed.record(context)
                    context.knock(knocked)
                    context.refreshRelayBinding()
                }
                #expect(observed.relay == nil)
                #expect(observed.heardAnything)
                #expect(target.receive(timeoutMilliseconds: 150) == nil)
            }
        }
    }
}
