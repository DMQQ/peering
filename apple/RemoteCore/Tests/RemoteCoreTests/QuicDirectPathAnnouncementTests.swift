import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    @Suite("A mover keeps the addresses it is told before it runs")
    struct QuicDirectPathAnnouncementTests {
        @Test("a listener-role mover handed the phone's addresses before run() knocks toward its IPv6 ones on the first tick")
        func announcementBeforeRunIsKept() async throws {
            try await withTestEnds { _, mac in
                let tokenRelay = try TokenRelay()
                defer { tokenRelay.stop() }
                let relayAddress = try #require(QuicAddress(host: "127.0.0.1", port: tokenRelay.port))
                let macLink = try QuicFrameLink.listen(port: 0, relay: .init(address: relayAddress, token: TokenRelay.token(1)), configuration: QuicConfiguration(identity: mac), label: "test.mac")
                defer { macLink.close() }
                let mover = QuicDirectPath(link: macLink, relay: relayAddress, role: .listener, videoToken: TokenRelay.token(1), peerLookup: RelayPeerLookup(open: { PeerUnknownLink() }), onChange: { _ in })
                mover.announced(DirectCandidates(addresses: ["2001:db8:2::20:60000"]))
                let actions = mover.lock.withLock { mover.policy.tick(now: .now, silence: nil) }
                #expect(actions.contains(.knock(.fixture("2001:db8:2::20:60000"))))
            }
        }
    }
}
