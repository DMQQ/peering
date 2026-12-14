import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("The direct-path mover acting on a real link")
    struct QuicDirectPathMoverTests {
        private func withRig(_ body: (LoopbackMoverRig) async throws -> Void) async throws {
            try await withTestEnds { client, mac in
                let rig = try await LoopbackMoverRig.make(client, mac)
                defer { rig.close() }
                try await body(rig)
            }
        }

        @Test("the relay naming the Mac makes the mover report the address and remember it")
        func aNamedPeerIsReportedAndRemembered() async throws {
            try await withRig { rig in
                let changes = LoopbackMoverChanges()
                let mover = rig.mover(.peer(host: "::1", port: 9), changes: changes)
                let running = Task { await mover.run() }
                defer { running.cancel() }
                let probing = ClientSession.DirectPath.probing(peer: "::1:9")
                #expect(await changes.wait { $0.contains(.report(probing)) })
                #expect(mover.outcome == probing)
                #expect(mover.lastKnownPeer == QuicAddress.fixture("::1:9"))
            }
        }

        @Test("a relay that has not heard the Mac, or cannot be asked, is reported as having no address")
        func noAddressIsReported() async throws {
            try await withRig { rig in
                for answer in [LoopbackPeerAnswer.Answer.notHeardYet, .dropped] {
                    let changes = LoopbackMoverChanges()
                    let mover = rig.mover(answer, changes: changes)
                    let running = Task { await mover.run() }
                    #expect(await changes.wait { $0.contains(.report(.noAddress)) })
                    #expect(mover.outcome == .noAddress)
                    #expect(mover.lastKnownPeer == nil)
                    running.cancel()
                    await running.value
                }
            }
        }

        @Test("an address the relay names that cannot be opened is reported as unusable, not tried")
        func anUnusableAddressIsReported() async throws {
            try await withRig { rig in
                let changes = LoopbackMoverChanges()
                let mover = rig.mover(.peer(host: "not an address", port: 7), changes: changes)
                let running = Task { await mover.run() }
                defer { running.cancel() }
                #expect(await changes.wait { $0.contains(.report(.addressUnusable(peer: "not an address:7"))) })
                #expect(mover.lastKnownPeer == nil)
            }
        }

        @Test("an address that answers the echo is probed, validated and moved onto, and the mover says so")
        func echoThenProbeThenMove() async throws {
            try await withRig { rig in
                let changes = LoopbackMoverChanges()
                let mover = rig.mover(.peer(host: "::1", port: rig.macAddress.port), changes: changes)
                #expect(!mover.isDirect)
                let running = Task { await mover.run() }
                defer { running.cancel() }
                let opened = ClientSession.DirectPath.open(peer: "::1:\(rig.macAddress.port)")
                #expect(await changes.wait { $0.contains(.onPath(.punched)) })
                #expect(changes.all.contains(.report(opened)))
                #expect(mover.isDirect)
                #expect(mover.directKind == .punched)
                #expect(mover.outcome == opened)
            }
        }

        @Test("the network changing under the session renews the relay route and resets the report")
        func aNetworkChangeRenewsTheRoute() async throws {
            try await withRig { rig in
                let changes = LoopbackMoverChanges()
                let networkChanges = Counter()
                let mover = rig.mover(.notHeardYet, restarts: { networkChanges.value }, changes: changes)
                let running = Task { await mover.run() }
                defer { running.cancel() }
                #expect(await changes.wait { $0.contains(.report(.noAddress)) })
                networkChanges.add()
                #expect(await changes.wait { $0.contains(.renewRelay) && $0.contains(.report(.notTried)) })
            }
        }

        @Test("stopping the mover removes its path handler from the link")
        func stoppingClearsTheHandler() async throws {
            try await withRig { rig in
                let changes = LoopbackMoverChanges()
                let mover = rig.mover(.notHeardYet, changes: changes)
                let running = Task { await mover.run() }
                #expect(await loopbackEventually { rig.phone.onPathEvent != nil })
                running.cancel()
                await running.value
                #expect(rig.phone.onPathEvent == nil)
            }
        }

        @Test("a mover remembers an address from an earlier mover, and takes the Mac's announcement, dropping what is not an address")
        func rememberedAndAnnouncedAddresses() async throws {
            try await withRig { rig in
                let mover = rig.mover(.notHeardYet, changes: LoopbackMoverChanges())
                mover.remember(peer: rig.macAddress)
                #expect(mover.lastKnownPeer == rig.macAddress)
                mover.announced(DirectCandidates(addresses: ["192.168.1.20:51515", "garbage", "2001:db8::1:4000"]))
                let announced = mover.lock.withLock { mover.policy.announced.map(\.address) }
                #expect(announced == [.fixture("192.168.1.20:51515"), .fixture("2001:db8::1:4000")])
            }
        }
    }
}
