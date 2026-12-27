import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    @Suite("A path quiche already validated is not waited on")
    struct QuicDirectPathReprobeTests {
        private let relay = QuicAddress.fixture("65.21.127.107:3479")
        private let punched = QuicAddress.fixture("203.0.113.7:50000")
        private let lan = QuicAddress.fixture("192.168.1.20:51515")
        private let start = ContinuousClock.Instant.now

        @Test("after falling back from a direct address, returning to it needs a fresh echo answer, not a probe")
        func aLeftAddressIsAskedBeforeItIsProbedAgain() {
            var policy = QuicDirectPathPolicy.dialer(relay: relay, now: start)
            policy.announcedAddresses([lan])
            #expect(policy.echoAnswered(lan, now: start) == [.probe(lan)])
            _ = policy.handle(.validated(local: relay, peer: lan))
            #expect(policy.direct == lan)
            _ = policy.checkPath(now: start, silence: .seconds(3))
            #expect(policy.direct == nil)
            let next = policy.tick(now: start, silence: .zero)
            #expect(next.contains(.echo(lan)))
            #expect(!next.contains(.probe(lan)))
        }

        @Test("an address validated without beating the path in use can be probed again later")
        func aValidatedAddressThatDoesNotWinLeavesProbing() {
            var policy = QuicDirectPathPolicy.dialer(relay: relay, now: start)
            policy.announcedAddresses([lan])
            _ = policy.peerAddressAnswered(punched)
            #expect(policy.echoAnswered(punched, now: start) == [.probe(punched)])
            #expect(policy.echoAnswered(lan, now: start) == [.probe(lan)])
            _ = policy.handle(.validated(local: relay, peer: lan))
            #expect(policy.handle(.validated(local: relay, peer: punched)).isEmpty)
            #expect(policy.direct == lan)
            _ = policy.checkPath(now: start, silence: .seconds(3))
            // Once the hold-down that follows a path going silent is over: inside it one old answer is not enough.
            #expect(policy.tick(now: start + .seconds(11), silence: .zero).contains(.probe(punched)))
        }

        @Test("a carried-over mover on a relay path quiche already validated settles without a path event")
        func aValidatedRelayPathEndsTheCarryOverMove() async throws {
            try await withTestEnds { client, mac in
                let tokenRelay = try TokenRelay()
                defer { tokenRelay.stop() }
                let relayAddress = try #require(QuicAddress(host: "127.0.0.1", port: tokenRelay.port))
                let macLink = try QuicFrameLink.listen(port: 0, relay: .init(address: relayAddress, token: TokenRelay.token(1)), configuration: QuicConfiguration(identity: mac), label: "test.mac")
                defer { macLink.close() }
                macLink.onFrame = { [weak macLink] frame in macLink?.send(frame) }
                let phone = try QuicFrameLink.dial(relayAddress, relay: .init(address: relayAddress, token: TokenRelay.token(0)), configuration: QuicConfiguration(identity: client), label: "test.phone")
                defer { phone.close() }
                let received = Received()
                phone.onFrame = { received.add($0) }
                let hello = Frame(kind: .command, payload: Data("via relay".utf8))
                phone.send(hello)
                #expect(await received.wait { $0.contains(hello) })

                let changes = Changes()
                let mover = QuicDirectPath(link: phone, relay: relayAddress, role: .dialer, videoToken: TokenRelay.token(0), startsOnRelay: false, peerLookup: RelayPeerLookup(open: { PeerUnknownLink() }), onChange: { changes.add($0) })
                #expect(mover.isMovingToRelay)
                let running = Task { await mover.run() }
                defer { running.cancel() }
                #expect(await changes.wait { $0.contains(.onPath(.relay)) })
                #expect(!mover.isMovingToRelay)
            }
        }
    }
}

/// `@unchecked Sendable`: `changes` is guarded by `lock`.
private final class Changes: @unchecked Sendable {
    private let lock = NSLock()
    private var changes: [QuicDirectPath.Change] = []

    func add(_ change: QuicDirectPath.Change) { lock.withLock { changes.append(change) } }

    func wait(seconds: Double = 5, until condition: ([QuicDirectPath.Change]) -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if lock.withLock({ condition(changes) }) { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return lock.withLock { condition(changes) }
    }
}
