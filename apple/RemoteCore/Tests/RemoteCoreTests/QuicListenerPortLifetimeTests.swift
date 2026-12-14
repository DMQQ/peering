import Darwin
import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("How long a listener keeps its relay ports and half-open handshakes")
    struct QuicListenerPortLifetimeTests {
        private static let discard = QuicEndpoint.RelayRoute(address: .fixture("127.0.0.1:9"), token: Data(repeating: 1, count: 16))

        private static func listener(_ identity: SelfSignedIdentity) throws -> QuicListener {
            let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: identity), label: "test.listener")
            listener.onLink = { link, _ in link.onFrame = { [weak link] frame in link?.send(frame) } }
            return listener
        }

        private static func attachPort(to listener: QuicListener, route: QuicEndpoint.RelayRoute = discard) async throws -> (descriptor: Int32, address: QuicAddress) {
            let before = listener.portDescriptors
            try listener.attachRelay(route)
            #expect(await loopbackEventually { listener.portDescriptors.count == before.count + 1 })
            let descriptor = try #require(listener.portDescriptors.subtracting(before).first)
            return (descriptor, try #require(loopbackAddress(ofSocket: descriptor)))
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

        @Test("a relay port nobody ever used is closed once its arrival window passes, and not before")
        func anUnusedPortIsClosedAfterThirtySeconds() async throws {
            try await withTestEnds { _, mac in
                let listener = try Self.listener(mac)
                defer { listener.cancel() }
                _ = try await Self.attachPort(to: listener)
                let attached = ContinuousClock.now

                listener.tend(at: attached + .seconds(29))
                #expect(listener.portDescriptors.count == 1)
                listener.tend(at: attached + .seconds(31))
                #expect(listener.portDescriptors.isEmpty)
            }
        }

        @Test("a port in use is kept, and one that fell out of use is closed after two minutes")
        func aPortInUseIsKeptUntilDisused() async throws {
            try await withTestEnds { client, mac in
                let listener = try Self.listener(mac)
                defer { listener.cancel() }
                let port = try await Self.attachPort(to: listener)
                let phone = try await Self.connectedPhone(client, to: port.address)
                defer { phone.close() }
                let heard = ContinuousClock.now

                listener.tend(at: heard + .seconds(60))
                #expect(listener.portDescriptors == [port.descriptor], "past the arrival window but in use")
                listener.tend(at: heard + .seconds(119))
                #expect(listener.portDescriptors == [port.descriptor])
                listener.tend(at: heard + .seconds(125))
                #expect(listener.portDescriptors.isEmpty)
            }
        }

        @Test("a port in use repeats its bind to the relay every ten seconds, and not sooner")
        func aPortInUseRefreshesItsRoute() async throws {
            try await withTestEnds { client, mac in
                let relay = try LoopbackSpy()
                defer { relay.close() }
                let listener = try Self.listener(mac)
                defer { listener.cancel() }
                let route = QuicEndpoint.RelayRoute(address: relay.address, token: Data(repeating: 7, count: 16))
                let port = try await Self.attachPort(to: listener, route: route)
                #expect(relay.receive()?.bytes == route.token, "the bind sent when the port was attached")
                let phone = try await Self.connectedPhone(client, to: port.address)
                defer { phone.close() }
                let heard = ContinuousClock.now

                listener.tend(at: heard + .seconds(5))
                #expect(relay.receive(timeoutMilliseconds: 150) == nil)
                listener.tend(at: heard + .seconds(11))
                #expect(relay.receive()?.bytes == route.token)
            }
        }

        @Test("a handshake past its deadline is dropped and an established connection is not")
        func onlyHalfOpenConnectionsExpire() async throws {
            try await withTestEnds { client, mac in
                let listener = try Self.listener(mac)
                defer { listener.cancel() }
                let lan = try #require(QuicAddress(host: "127.0.0.1", port: listener.localPort))
                let phone = try await Self.connectedPhone(client, to: lan)
                defer { phone.close() }
                let sender = try LoopbackInitialSender(configuration: QuicConfiguration(identity: client))
                try sender.sendInitial(to: lan)
                #expect(sender.waitUntilRead(by: lan))
                #expect(listener.halfOpenCount == 1)
                let opened = ContinuousClock.now

                listener.tend(at: opened + .seconds(9))
                #expect(listener.halfOpenCount == 1)
                listener.tend(at: opened + .seconds(11))
                #expect(listener.halfOpenCount == 0)
                #expect(listener.queue.sync { listener.entries.count } == 1)
                #expect(phone.isEstablished)
            }
        }
    }
}
