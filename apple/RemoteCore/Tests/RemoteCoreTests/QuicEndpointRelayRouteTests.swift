import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("A phone's socket adopting a relay route and answering what comes in on it")
    struct QuicEndpointRelayRouteTests {
        private static func route(_ relay: LoopbackSpy, token: UInt8) -> QuicEndpoint.RelayRoute {
            QuicEndpoint.RelayRoute(address: relay.address, token: Data(repeating: token, count: 16))
        }

        /// A phone on the LAN of a listener that echoes, with a relay it has not used yet.
        private static func lanPhone(_ client: SelfSignedIdentity, _ mac: SelfSignedIdentity) async throws -> (listener: QuicListener, phone: QuicFrameLink) {
            let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
            listener.onLink = { link, _ in link.onFrame = { [weak link] frame in link?.send(frame) } }
            let phone = try QuicFrameLink.dial(try #require(QuicAddress(host: "127.0.0.1", port: listener.localPort)), relay: nil, configuration: QuicConfiguration(identity: client), label: "test.phone")
            let received = Received()
            phone.onFrame = { received.add($0) }
            let hello = Frame(kind: .command, payload: Data("hello".utf8))
            phone.send(hello)
            #expect(await received.wait { $0.contains(hello) })
            return (listener, phone)
        }

        @Test("adopting a relay route binds its token, sends the route's packets with it, and a later route replaces the first")
        func useRelaySwapsTheRoute() async throws {
            try await withTestEnds { client, mac in
                let first = try LoopbackSpy()
                let second = try LoopbackSpy()
                defer { first.close(); second.close() }
                let (listener, phone) = try await Self.lanPhone(client, mac)
                defer { listener.cancel(); phone.close() }
                let endpoint = try #require(phone.endpoint)

                phone.useRelay(Self.route(first, token: 1))
                #expect(first.receive()?.bytes == Data(repeating: 1, count: 16), "a bare token tells the relay where this end is")
                #expect(endpoint.queue.sync { endpoint.relayAddress } == first.address)

                let target = first.address
                phone.onPath { context in
                    guard let context else { return }
                    context.connection.probePath(local: context.local, peer: target)
                }
                let probe = try #require(first.receive(matching: { $0.count > 16 }))
                #expect(probe.bytes.starts(with: Data(repeating: 1, count: 16)), "every packet to the relay carries the token")

                phone.useRelay(Self.route(second, token: 2))
                #expect(second.receive()?.bytes == Data(repeating: 2, count: 16))
                #expect(endpoint.queue.sync { endpoint.relayAddress } == second.address)
            }
        }

        @Test("a mover's refresh, knock and echo reach the network, and only an answer to its own question counts")
        func theMoversSocketCalls() async throws {
            try await withTestEnds { client, mac in
                let relay = try LoopbackSpy()
                let peer = try LoopbackSpy()
                defer { relay.close(); peer.close() }
                let (listener, phone) = try await Self.lanPhone(client, mac)
                defer { listener.cancel(); phone.close() }
                phone.useRelay(Self.route(relay, token: 3))
                #expect(relay.receive() != nil)

                let target = peer.address
                phone.onPath { context in
                    context?.refreshRelayBinding()
                    context?.knock(target)
                    context?.echo(target)
                }
                #expect(relay.receive()?.bytes == Data(repeating: 3, count: 16))
                let knock = try #require(peer.receive())
                #expect(knock.bytes == Data([0]))
                let question = try #require(peer.receive(matching: { DirectProbe.reply(to: $0) != nil }))

                let endpoint = try #require(phone.endpoint)
                let unasked = try #require(DirectProbe.reply(to: DirectProbe.request()))
                let (taken, answered) = endpoint.queue.sync { (endpoint.receivePacket(unasked, from: target), endpoint.takeProbeReplies()) }
                #expect(!taken)
                #expect(answered.isEmpty, "a reply nobody asked for proves nothing")
                peer.send(try #require(DirectProbe.reply(to: question.bytes)), to: question.from)
                #expect(await loopbackEventually { endpoint.queue.sync { endpoint.takeProbeReplies() } == [target] })
            }
        }

        @Test("a relay route adopted after the phone hung up sends nothing")
        func aRouteAdoptedAfterTheCloseIsNotBound() async throws {
            try await withTestEnds { client, _ in
                let relay = try LoopbackSpy()
                defer { relay.close() }
                let endpoint = try QuicEndpoint.connect(to: relay.address, configuration: QuicConfiguration(identity: client), queue: DispatchQueue(label: "test.phone"))
                endpoint.start(QuicEndpoint.Events())
                #expect(relay.receive() != nil, "the first packet of the dial")
                endpoint.cancel()
                endpoint.useRelay(Self.route(relay, token: 6))
                endpoint.queue.sync {}
                #expect(relay.receive(matching: { $0 == Data(repeating: 6, count: 16) }, timeoutMilliseconds: 150) == nil)
            }
        }

        @Test("a relay's ping and pong are not packets for the connection, and only its pong from the relay counts as an answer")
        func relayPingAndPong() async throws {
            try await withTestEnds { client, _ in
                let relay = try LoopbackSpy()
                let elsewhere = try LoopbackSpy()
                defer { relay.close(); elsewhere.close() }
                let phone = try QuicFrameLink.dial(relay.address, relay: Self.route(relay, token: 5), configuration: QuicConfiguration(identity: client), label: "test.phone")
                defer { phone.close() }
                let endpoint = try #require(phone.endpoint)

                let outcome = endpoint.queue.sync { () -> [Bool] in
                    let taken = [
                        endpoint.receivePacket(RelayStreamFrames.ping, from: relay.address),
                        endpoint.receivePacket(RelayStreamFrames.pong, from: elsewhere.address),
                    ]
                    let answeredByStranger = endpoint.relayAnswered
                    let fromRelay = endpoint.receivePacket(RelayStreamFrames.pong, from: relay.address)
                    return taken + [answeredByStranger, fromRelay, endpoint.relayAnswered]
                }
                #expect(outcome == [false, false, false, false, true])
            }
        }
    }
}
