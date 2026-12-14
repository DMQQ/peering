import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("The direct-path mover leaving a path, and being refused")
    struct QuicDirectPathMoverFallbackTests {
        private func withRig(_ body: (LoopbackMoverRig) async throws -> Void) async throws {
            try await withTestEnds { client, mac in
                let rig = try await LoopbackMoverRig.make(client, mac)
                defer { rig.close() }
                try await body(rig)
            }
        }

        /// Spends every connection id the peer left for new paths, so the next probe is refused.
        private static func exhaustSpareIDs(of phone: QuicFrameLink) async {
            for index in 1...10 {
                let spare = QuicAddress.fixture("198.51.100.\(index):9")
                await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
                    phone.onPath { context in
                        if let context { _ = context.connection.probePath(local: context.local, peer: spare) }
                        done.resume()
                    }
                }
            }
        }

        @Test("a direct path that fails is left for the relay: the route is refreshed, the move is tried, and the owner is told")
        func aFailedDirectPathFallsBackToTheRelay() async throws {
            try await withRig { rig in
                let changes = LoopbackMoverChanges()
                let mover = rig.mover(.peer(host: "::1", port: rig.macAddress.port), changes: changes)
                let running = Task { await mover.run() }
                defer { running.cancel() }
                #expect(await changes.wait { $0.contains(.onPath(.punched)) })
                await Self.exhaustSpareIDs(of: rig.phone)
                _ = rig.relay.receive(timeoutMilliseconds: 150)

                let failed = QuicConnection.PathEvent.failedValidation(local: rig.macAddress, peer: rig.macAddress)
                let handler = try #require(rig.phone.onPathEvent)
                handler(failed)
                #expect(await changes.wait { $0.contains(.onPath(.relay)) })
                #expect(!mover.isDirect)
                #expect(mover.isMovingToRelay)
                #expect(rig.relay.receive(matching: { $0 == rig.token }) != nil, "the relay is told where this phone is before the move back")
                #expect(await changes.wait { $0.contains(.renewRelay) }, "no id is left to open the path back, so the move is refused and a new route is asked for")
            }
        }

        @Test("a probe quiche refuses is reported once, with how many ids are left")
        func aRefusedProbeIsReportedOnce() async throws {
            try await withRig { rig in
                await Self.exhaustSpareIDs(of: rig.phone)
                let changes = LoopbackMoverChanges()
                let mover = rig.mover(.peer(host: "::1", port: rig.macAddress.port), changes: changes)
                let running = Task { await mover.run() }
                defer { running.cancel() }
                #expect(await changes.wait { $0.contains(.probeRefused(spareIDs: 0)) })

                // Eligible again at once, so a second refusal is not waited on for a second.
                mover.lock.withLock { mover.policy.probeRefused(rig.macAddress, now: .now - .seconds(30)) }
                #expect(!(await changes.wait(seconds: 3) { changes in changes.filter { if case .probeRefused = $0 { true } else { false } }.count > 1 }))
                #expect(!mover.isDirect)
            }
        }

        @Test("the Mac's mover knocks on the address the relay names, through the relay port its connection uses")
        func theListenerKnocksOnTheRelaysAnswer() async throws {
            try await withTestEnds { client, mac in
                let relay = try LoopbackSpy()
                let phoneSide = try LoopbackSpy()
                defer { relay.close(); phoneSide.close() }
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                defer { listener.cancel() }
                let links = LinkBox()
                listener.onLink = { link, _ in
                    links.link = link
                    link.onFrame = { [weak link] frame in link?.send(frame) }
                }
                try listener.attachRelay(.init(address: relay.address, token: Data(repeating: 8, count: 16)))
                #expect(await loopbackEventually { listener.portDescriptors.count == 1 })
                let descriptor = try #require(listener.portDescriptors.first)
                let portAddress = try #require(loopbackAddress(ofSocket: descriptor))
                let phone = try QuicFrameLink.dial(portAddress, relay: nil, configuration: QuicConfiguration(identity: client), label: "test.phone")
                defer { phone.close() }
                let received = Received()
                phone.onFrame = { received.add($0) }
                let hello = Frame(kind: .command, payload: Data("hello".utf8))
                phone.send(hello)
                #expect(await received.wait { $0.contains(hello) })
                let macLink = try #require(links.link)

                let changes = LoopbackMoverChanges()
                let phonePort = phoneSide.address.port
                let mover = QuicDirectPath(
                    link: macLink, relay: relay.address, role: .listener, videoToken: Data(repeating: 8, count: 16),
                    peerLookup: RelayPeerLookup(open: { LoopbackPeerAnswer(.peer(host: "127.0.0.1", port: phonePort)) }),
                    onChange: { changes.add($0) }
                )
                let running = Task { await mover.run() }
                defer { running.cancel() }
                let knock = try #require(phoneSide.receive(matching: { $0 == Data([0]) }, timeoutMilliseconds: 8000))
                #expect(knock.from.port == portAddress.port)
                #expect(await changes.wait { $0.contains(.report(.probing(peer: "127.0.0.1:\(phonePort)"))) })
            }
        }
    }
}
