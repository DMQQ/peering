import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("What the QUIC probe says when it cannot reach the Mac")
    struct QuicProbeFailureTests {
        @Test("a host that is not a numeric address is reported and nothing is dialled")
        func nonNumericHost() async throws {
            try await withIdentity(role: .client, commonName: "Test iPhone") { client in
                let report = await QuicProbe.run(host: "mac.local", port: 1, identity: client)
                #expect(report.lines == ["mac.local is not a numeric address"])
            }
        }

        @Test("a Mac that never answers is given five seconds and then reported as not shaking hands")
        func silentMac() async throws {
            try await withIdentity(role: .client, commonName: "Test iPhone") { client in
                let silent = try LoopbackSpy()
                defer { silent.close() }
                let report = await QuicProbe.run(host: "127.0.0.1", port: silent.address.port, identity: client)
                #expect(report.lines.count == 1)
                #expect(report.lines.first?.hasPrefix("no handshake within 5 s from ") == true)
            }
        }
    }
}
