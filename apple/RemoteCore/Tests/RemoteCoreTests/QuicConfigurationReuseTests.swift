import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("One QUIC configuration for an identity")
    struct QuicConfigurationReuse {
        @Test func anIdentityHandsOutTheConfigurationItAlreadyMade() async throws {
            try await withIdentity(role: .client, commonName: "Test iPhone") { identity in
                let first = try identity.quicConfiguration()
                let second = try identity.quicConfiguration()

                #expect(first === second)
            }
        }

        @Test("the key still signs and still exports after a configuration wiped its copy")
        func theKeySurvivesTheWipe() async throws {
            try await withTestEnds { client, mac in
                _ = try QuicConfiguration(identity: mac)
                _ = try QuicConfiguration(identity: client)
                let message = Data("still mine".utf8)
                #expect(try !client.signature(for: message).isEmpty)

                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                defer { listener.cancel() }
                let phone = try QuicFrameLink.dial(try #require(QuicAddress(host: "127.0.0.1", port: listener.localPort)), relay: nil, configuration: QuicConfiguration(identity: client), label: "test.phone")
                defer { phone.close() }

                #expect(await loopbackEventually { phone.isEstablished }, "configurations made after the first could not complete a handshake")
                #expect(phone.peerPublicKey == mac.publicKeyBytes)
            }
        }

        @Test func oneConfigurationServesDialsMadeAtTheSameTime() async throws {
            try await withTestEnds { client, mac in
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                defer { listener.cancel() }
                let address = try #require(QuicAddress(host: "127.0.0.1", port: listener.localPort))
                let configuration = try client.quicConfiguration()

                let phones = try await withThrowingTaskGroup(of: QuicFrameLink.self) { group in
                    for index in 0..<6 {
                        group.addTask { try QuicFrameLink.dial(address, relay: nil, configuration: configuration, label: "test.phone.\(index)") }
                    }
                    return try await group.reduce(into: []) { $0.append($1) }
                }
                defer { for phone in phones { phone.close() } }

                #expect(await loopbackEventually { phones.allSatisfy(\.isEstablished) }, "not every dial sharing the configuration connected")
            }
        }
    }
}
