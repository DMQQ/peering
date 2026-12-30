import Foundation
import Network
import Testing

@testable import RemoteCore

private final class DirectPathTape: @unchecked Sendable {
    /// Guards `outcomes` and `addresses`.
    private let lock = NSLock()
    private var outcomes: [ClientSession.DirectPath] = []
    private var addresses: [[String]] = []

    func record(_ event: ClientSession.Event) {
        switch event {
        case .directPath(let outcome): lock.withLock { outcomes.append(outcome) }
        case .hostAddresses(let list): lock.withLock { addresses.append(list) }
        default: break
        }
    }

    var directPaths: [ClientSession.DirectPath] { lock.withLock { outcomes } }
    var hostAddresses: [[String]] { lock.withLock { addresses } }
}

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("The session's side of the direct path")
    struct ClientSessionDirectPathGlue {
        private static let hostID = "direct-mac"

        private func withPhone(
            _ body: (ScriptedMac, ClientSession, SessionLog, DirectPathTape, FakeRelay) async throws -> Void
        ) async throws {
            let pins = TestPins()
            defer { pins.destroy() }
            try await withTestEnds { client, macIdentity in
                #expect(pins.store.record(hostID: Self.hostID, publicKey: macIdentity.publicKeyBytes))
                let mac = try ScriptedMac(identity: macIdentity)
                await mac.start()
                defer { mac.stop() }
                let relay = try FakeRelay(forwardingTo: mac.port)
                let log = SessionLog()
                let tape = DirectPathTape()
                let session = ClientSession(
                    identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store,
                    onEvent: { log.record($0); tape.record($0) }
                )
                defer { session.disconnect() }
                try await body(mac, session, log, tape, relay)
            }
        }

        private func dialThroughRelay(
            _ mac: ScriptedMac, _ relay: FakeRelay, _ session: ClientSession, _ log: SessionLog,
            announcing: ((inout ServerHello) -> Void)? = nil
        ) async throws -> MacLink {
            session.relayRoutes = FakeRelayRoutes().routes { relay.session }
            let attempt = Task {
                await session.connect(to: .relay(hostID: Self.hostID, name: "Mac", entitlement: RelayEntitlement()), timeout: 10)
            }
            let link = try #require(await mac.nextConnection(), "the client never connected through the relay")
            _ = try await link.expect(.connectionRole)
            _ = try await link.expect(.clientHello)
            var hello = ServerHello(serverID: Self.hostID, hostName: "Scripted Mac", protocolVersion: ProtocolInfo.version, alreadyPaired: true)
            announcing?(&hello)
            link.send(.serverHello, hello)
            await attempt.value
            try #require(await log.wait { $0.isReady }, "the session did not reach ready: \(log.phases)")
            return link
        }

        @Test func aMacThatReadsCandidatesIsToldThePhonesOnceAnAnsweringSessionIsReady() async throws {
            try await withPhone { mac, session, log, _, relay in
                let link = try await dialThroughRelay(mac, relay, session, log) { $0.acceptsClientCandidates = true }
                let macSide = AnsweringMac(link, answersPings: true)

                #expect(await waitUntil(within: 5) { !macSide.frames(.directCandidates).isEmpty }, "the phone never announced its addresses")
                let announced = try MessageCodec.decode(DirectCandidates.self, from: macSide.frames(.directCandidates)[0].payload)
                // Empty on a machine with no global IPv6 address, so compared with what this machine has.
                let port = try #require(session.connection()?.quic?.localPort)
                #expect(announced.addresses == HostCandidates.current(port: port, includeLocal: false))
            }
        }

        @Test func aDisconnectWhileAMoverIsBuiltLeavesNoMoverOnTheSession() async throws {
            try await withPhone { mac, session, log, _, relay in
                let link = try await dialThroughRelay(mac, relay, session, log)
                let connection = try #require(session.connection())
                // The lookup is taken after the connection's link is read and before the mover is installed: the person hangs up right there.
                session.relayRoutes = RelayRoutes(
                    requestSession: { _, _, _, _ in relay.session },
                    peerLookup: { [weak session] in
                        session?.disconnect()
                        return RelayPeerLookup(open: { PeerUnknownLink() })
                    }
                )

                session.startQuicDirectPath(on: connection, relay: relay.session)

                #expect(session.phase == .disconnected)
                #expect(session.lock.withLock { session.path.mover == nil && session.tasks.directPath == nil }, "a mover was installed on a session already torn down")
                withExtendedLifetime(link) {}
            }
        }

        @Test func aMacThatNeverSaidItReadsCandidatesIsNotSentAny() async throws {
            try await withPhone { mac, session, log, _, relay in
                let link = try await dialThroughRelay(mac, relay, session, log)
                let macSide = AnsweringMac(link, answersPings: true)

                #expect(await waitUntil(within: 5) { macSide.frames(.ping).count >= 2 })
                #expect(macSide.frames(.directCandidates).isEmpty, "a Mac that cannot read candidates was sent some")
            }
        }

        @Test func addressesTheMacAnnouncesMidHandshakeAreReportedOnceTheSessionIsReady() async throws {
            try await withPhone { mac, session, log, tape, relay in
                session.relayRoutes = FakeRelayRoutes().routes { relay.session }
                let attempt = Task {
                    await session.connect(to: .relay(hostID: Self.hostID, name: "Mac", entitlement: RelayEntitlement()), timeout: 10)
                }
                let link = try #require(await mac.nextConnection(), "the client never connected through the relay")
                _ = try await link.expect(.connectionRole)
                _ = try await link.expect(.clientHello)
                link.send(.directCandidates, DirectCandidates(addresses: ["10.9.8.7:1234"]))
                link.sendHello(serverID: Self.hostID, alreadyPaired: true)
                await attempt.value

                #expect(await log.wait { $0.isReady }, "an announcement ahead of the hello stopped the handshake: \(log.phases)")
                #expect(await waitUntil(within: 5) { tape.hostAddresses == [["10.9.8.7:1234"]] }, "addresses announced mid-handshake were lost")
                let ready = try #require(log.all.firstIndex { if case .phase(.ready) = $0 { true } else { false } })
                let announced = try #require(log.all.firstIndex { if case .hostAddresses = $0 { true } else { false } })
                #expect(ready < announced, "the addresses were reported before the hello was checked")
            }
        }

        @Test func anAnnouncementThatCannotBeReadIsDropped() async throws {
            try await withPhone { mac, session, log, tape, relay in
                let link = try await dialThroughRelay(mac, relay, session, log)
                link.send(Frame(kind: .directCandidates, payload: Data("junk".utf8)))
                link.send(.directCandidates, DirectCandidates(addresses: ["10.9.8.7:1234"]))

                #expect(await waitUntil(within: 5) { !tape.hostAddresses.isEmpty })
                #expect(tape.hostAddresses == [["10.9.8.7:1234"]])
                #expect(session.isReady)
            }
        }

        @Test(.timeLimit(.minutes(1))) func aRelaySessionWithNowhereToKnockGivesUpOnceWithTheRelaysReason() async throws {
            try await withPhone { mac, session, log, tape, relay in
                let link = try await dialThroughRelay(mac, relay, session, log)
                let macSide = AnsweringMac(link, answersPings: true)

                let gaveUp = await waitUntil(within: ClientSession.DirectPath.verdictAfter + 12) {
                    tape.directPaths.contains(.gaveUp(.relayHasNoAddress))
                }
                #expect(gaveUp, "the attempt never came to a verdict: \(tape.directPaths)")
                #expect(tape.directPaths.filter { $0 == .gaveUp(.relayHasNoAddress) }.count == 1, "the verdict was reported more than once")
                #expect(session.isReady)
                #expect(!macSide.frames(.ping).isEmpty)
            }
        }

        @Test func aNetworkChangeOnARelaySessionKeepsItReadyAndTheMacAsked() async throws {
            try await withPhone { mac, session, log, _, relay in
                let link = try await dialThroughRelay(mac, relay, session, log)
                let macSide = AnsweringMac(link, answersPings: true)
                let before = macSide.frames(.ping).count

                session.restartDirectPath()
                #expect(await waitUntil(within: 5) { macSide.frames(.ping).count > before + 1 })
                #expect(session.isReady)
                #expect(log.failure == nil)
            }
        }

        @Test func aNetworkChangeOnASessionWithNoRelayRightsLeavesItAlone() async throws {
            try await withPhone { mac, session, log, _, _ in
                let port = try #require(NWEndpoint.Port(rawValue: mac.port))
                let host = DiscoveredHost(
                    id: Self.hostID, name: "Scripted Mac", endpoint: .hostPort(host: "127.0.0.1", port: port),
                    protocolVersion: ProtocolInfo.version, interfaceCount: 1
                )
                let attempt = Task { await session.connect(to: .discovered(host), timeout: 10) }
                let link = try #require(await mac.nextConnection(), "the client never connected")
                try await greet(link, serverID: Self.hostID, alreadyPaired: true)
                await attempt.value
                try #require(await log.wait { $0.isReady })

                session.restartDirectPath()
                try await Task.sleep(for: .milliseconds(500))
                #expect(session.isReady)
                #expect(log.failure == nil)
            }
        }
    }
}
