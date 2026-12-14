import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("Which relay port a connection's packets use, and who owns a port")
    struct QuicListenerRelayRoutingTests {
        private struct Port {
            let descriptor: Int32
            let address: QuicAddress
        }

        private static func echoingListener(_ identity: SelfSignedIdentity) throws -> QuicListener {
            let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: identity), label: "test.listener")
            listener.onLink = { link, _ in link.onFrame = { [weak link] frame in link?.send(frame) } }
            return listener
        }

        private static func attachPort(to listener: QuicListener, route: QuicEndpoint.RelayRoute) async throws -> Port {
            let before = listener.portDescriptors
            try listener.attachRelay(route)
            #expect(await loopbackEventually { listener.portDescriptors.count == before.count + 1 })
            let descriptor = try #require(listener.portDescriptors.subtracting(before).first)
            return Port(descriptor: descriptor, address: try #require(loopbackAddress(ofSocket: descriptor)))
        }

        private static func connectedPhone(_ identity: SelfSignedIdentity, to address: QuicAddress) async throws -> QuicFrameLink {
            let phone = try QuicFrameLink.dial(address, relay: nil, configuration: QuicConfiguration(identity: identity), label: "test.phone")
            let received = Received()
            phone.onFrame = { received.add($0) }
            let hello = Frame(kind: .command, payload: Data("hello".utf8))
            phone.send(hello)
            #expect(await received.wait { $0.contains(hello) })
            return phone
        }

        @Test("a connection's replies leave through the port its packets arrived on, and from the listener's own socket once that port closes")
        func repliesFollowThePortTheyArrivedOn() async throws {
            try await withTestEnds { client, mac in
                let relay = try LoopbackSpy()
                let peer = try LoopbackSpy()
                defer { relay.close(); peer.close() }
                let listener = try Self.echoingListener(mac)
                defer { listener.cancel() }
                let route = QuicEndpoint.RelayRoute(address: relay.address, token: Data(repeating: 9, count: 16))
                let port = try await Self.attachPort(to: listener, route: route)
                let phone = try await Self.connectedPhone(client, to: port.address)
                defer { phone.close() }

                let heardThrough = listener.queue.sync { listener.entries.values.first.map { Set($0.replyVia.values) } }
                #expect(heardThrough == [port.descriptor])

                let payload = Data("a reply".utf8)
                let toPeer = QuicConnection.Packet(bytes: payload, destination: peer.address, delay: .zero)
                let toRelay = QuicConnection.Packet(bytes: payload, destination: relay.address, delay: .zero)
                let entry = try #require(listener.queue.sync { listener.entries.values.first })
                listener.queue.sync {
                    entry.replyVia[peer.address] = port.descriptor
                    entry.replyVia[relay.address] = port.descriptor
                    listener.send(toPeer, for: entry)
                    listener.send(toRelay, for: entry)
                }
                let direct = try #require(peer.receive())
                #expect(direct.bytes == payload, "a peer reached through the port gets the packet bare")
                #expect(direct.from.port == port.address.port)
                let relayed = try #require(relay.receive(matching: { $0.count > route.token.count }))
                #expect(relayed.bytes == route.token + payload, "the relay is sent the token in front")

                let (remaining, afterClose) = listener.queue.sync { () -> (Int, Int32?) in
                    if let open = listener.ports[port.descriptor] { listener.close(open) }
                    return (entry.replyVia.count, entry.replyVia[peer.address])
                }
                #expect(remaining == 0)
                #expect(afterClose == nil)
                listener.queue.sync { listener.send(toPeer, for: entry) }
                let own = try #require(peer.receive())
                #expect(own.bytes == payload)
                #expect(own.from.port == listener.localPort)
            }
        }

        @Test("removing a connection closes the relay ports it owns and leaves every other port open")
        func removingAConnectionClosesOnlyItsPorts() async throws {
            try await withTestEnds { client, mac in
                let relay = try LoopbackSpy()
                defer { relay.close() }
                let listener = try Self.echoingListener(mac)
                defer { listener.cancel() }
                let adopted = Counter()
                listener.onRelayAdopted = { _, _ in adopted.add() }
                let route = QuicEndpoint.RelayRoute(address: relay.address, token: Data(repeating: 9, count: 16))
                let first = try await Self.attachPort(to: listener, route: route)
                let second = try await Self.attachPort(to: listener, route: route)
                let unused = try await Self.attachPort(to: listener, route: route)
                let firstPhone = try await Self.connectedPhone(client, to: first.address)
                let secondPhone = try await Self.connectedPhone(client, to: second.address)
                defer { firstPhone.close(); secondPhone.close() }

                let removed = listener.queue.sync { () -> Bool in
                    guard let key = listener.entries.first(where: { $0.value.replyVia.values.contains(first.descriptor) })?.key else { return false }
                    listener.remove(key)
                    return true
                }
                #expect(removed)
                #expect(listener.portDescriptors == [second.descriptor, unused.descriptor])
                #expect(adopted.value == 0, "a new connection through a port is not a carry-over")
            }
        }
    }
}
