import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("A probe to a path nobody answers on")
    struct QuicConnectionPathEventTests {
        @Test("a path whose probes go unanswered is reported as failed validation, and the connection stays on the one it had")
        func anUnansweredProbeFailsValidation() async throws {
            try await withTestEnds { client, mac in
                let network = try SimulatedNetwork(phone: QuicConfiguration(identity: client), mac: QuicConfiguration(identity: mac))
                try network.establish()
                network.unreachable = [network.directAddress]
                #expect(network.phone.connection.probePath(local: network.phoneAddress, peer: network.directAddress))

                var events: [QuicConnection.PathEvent] = []
                try network.run(until: {
                    events += network.phone.connection.pathEvents()
                    return events.contains { if case .failedValidation = $0 { true } else { false } }
                }, within: 30)
                let failed = QuicConnection.PathEvent.failedValidation(local: network.phoneAddress, peer: network.directAddress)
                #expect(events.contains(failed))

                let frame = Frame(kind: .command, payload: Data("still here".utf8))
                network.phone.send(frame)
                try network.run(until: { network.arrived.mac.contains(frame) })
                #expect(network.arrived.mac.contains(frame))
            }
        }
    }
}
