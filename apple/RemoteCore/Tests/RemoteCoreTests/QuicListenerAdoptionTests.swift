import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("A connection that began on the LAN arriving through a relay port")
    struct QuicListenerAdoptionTests {
        private static func forgedPacket(carrying id: Data) -> Data {
            Data([0x40]) + id + Data(repeating: 0x5a, count: 40)
        }

        @Test("a forgery carrying the connection's real id cannot claim a relay port, and the real packets that follow adopt it once")
        func onlyAnAuthenticPacketAdoptsAPort() async throws {
            try await withTestEnds { client, mac in
                let relay = try TokenRelay()
                defer { relay.stop() }
                let relayAddress = try #require(QuicAddress(host: "127.0.0.1", port: relay.port))
                let forger = try LoopbackSpy()
                defer { forger.close() }
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                defer { listener.cancel() }
                let adopted = Counter()
                listener.onRelayAdopted = { _, _ in adopted.add() }
                listener.onLink = { link, _ in link.onFrame = { [weak link] frame in link?.send(frame) } }

                let phone = try QuicFrameLink.dial(try #require(QuicAddress(host: "127.0.0.1", port: listener.localPort)), relay: nil, configuration: QuicConfiguration(identity: client), label: "test.phone")
                defer { phone.close() }
                let received = Received()
                phone.onFrame = { received.add($0) }
                let events = PathEvents()
                phone.onPathEvent = { events.add($0) }
                let first = Frame(kind: .command, payload: Data("on the LAN".utf8))
                phone.send(first)
                #expect(await received.wait { $0.contains(first) })

                try listener.attachRelay(.init(address: relayAddress, token: TokenRelay.token(1)))
                #expect(await loopbackEventually { listener.portDescriptors.count == 1 })
                let descriptor = try #require(listener.portDescriptors.first)
                let portAddress = try #require(loopbackAddress(ofSocket: descriptor))
                let realID = try #require(listener.queue.sync { listener.entries.values.first?.connection.sourceIDs.first })

                forger.send(Self.forgedPacket(carrying: realID), to: portAddress)
                #expect(forger.waitUntilRead(by: portAddress))
                #expect(adopted.value == 0)
                #expect(listener.queue.sync { listener.ports[descriptor]?.owner } == nil, "a forgery does not claim the port")
                #expect(listener.queue.sync { listener.ports[descriptor]?.lastHeard } == nil)

                phone.useRelay(.init(address: relayAddress, token: TokenRelay.token(0)))
                phone.onPath { context in
                    guard let context else { return }
                    context.connection.probePath(local: context.local, peer: relayAddress)
                }
                #expect(await events.wait { $0.contains { if case .validated(_, relayAddress) = $0 { true } else { false } } })
                phone.onPath { context in
                    guard let context else { return }
                    context.connection.migrate(local: context.local, peer: relayAddress)
                }

                for index in 0..<3 {
                    let frame = Frame(kind: .command, payload: Data("through the relay \(index)".utf8))
                    phone.send(frame)
                    #expect(await received.wait { $0.contains(frame) })
                }
                #expect(adopted.value == 1, "once, not once per packet")
                #expect(listener.queue.sync { listener.ports[descriptor]?.owner } != nil)
            }
        }
    }
}
