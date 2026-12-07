import Foundation
import Testing

@testable import RemoteCore

@Suite("How fast the phone tries a direct path")
struct QuicDirectPathPolicyTimingTests {
    private let relay = QuicAddress(host: "65.21.127.107", port: 3479)!
    private let peer = QuicAddress(host: "203.0.113.7", port: 50_000)!
    private let start = ContinuousClock.Instant.now

    @Test("an address that never answers the echo is never probed, however long it is tried")
    func aSilentPeerIsNeverProbed() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        _ = policy.peerAddressAnswered(peer)
        for second in [1, 4, 10, 30] {
            let actions = policy.tick(now: start + .seconds(second), silence: nil)
            #expect(actions.contains(.echo(peer)))
            #expect(!actions.contains(.probe(peer)))
        }
    }

    @Test("while the relay cannot say where the Mac is, it is asked every second, not every three")
    func anUnknownPeerIsAskedForOften() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        var asks = 0
        for _ in 0..<12 where policy.tick(now: start, silence: nil).contains(.askRelay) { asks += 1 }
        #expect(asks == 3)
        _ = policy.peerAddressAnswered(peer)
        asks = 0
        for _ in 0..<12 where policy.tick(now: start, silence: nil).contains(.askRelay) { asks += 1 }
        #expect(asks == 1)
    }

    @Test("an address learnt after the fast rounds are spent gets fast rounds of its own")
    func aNewAddressIsTriedFast() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        for _ in 0..<20 { _ = policy.tick(now: start, silence: nil) }
        _ = policy.peerAddressAnswered(peer)
        #expect(policy.interval == DirectPathSchedule.fastInterval)
    }
}
