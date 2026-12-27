import Foundation
import Network
import Testing

@testable import RemoteCore

/// A relay whose answer to a request for a route waits until the test gives it.
private final class HeldRoutes: @unchecked Sendable {
    /// Guards `waiting` and `asks`.
    private let lock = NSLock()
    private var waiting: [CheckedContinuation<RelaySession, any Error>] = []
    private var asks = 0

    var requests: Int { lock.withLock { asks } }

    var routes: RelayRoutes {
        RelayRoutes(
            requestSession: { [self] _, _, _, _ in
                try await withCheckedThrowingContinuation { continuation in
                    lock.withLock {
                        asks += 1
                        waiting.append(continuation)
                    }
                }
            },
            peerLookup: { RelayPeerLookup(open: { PeerUnknownLink() }) }
        )
    }

    func answerFirst(_ result: Result<RelaySession, any Error>) {
        lock.withLock { waiting.isEmpty ? nil : waiting.removeFirst() }?.resume(with: result)
    }

    func refuseAll() {
        let left = lock.withLock { () -> [CheckedContinuation<RelaySession, any Error>] in
            defer { waiting = [] }
            return waiting
        }
        for continuation in left { continuation.resume(throwing: RelaySignallingError.timedOut) }
    }
}

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("What a session's waits do once the session has ended")
    struct ClientAttemptTasks {
        private static let hostID = "waiting-mac"
        private static let route = RelaySession(
            controlHost: "127.0.0.1", controlPort: 9, videoHost: "127.0.0.1", videoPort: 9,
            controlToken: Data(repeating: 1, count: 16), videoToken: Data(repeating: 1, count: 16), remainingSeconds: nil
        )

        /// A paired phone and a scripted Mac on the LAN that answers nothing but the hello, so no pong ever settles a check.
        private func withRig(_ body: (ScriptedMac, ClientSession, SessionLog) async throws -> Void) async throws {
            let pins = TestPins()
            defer { pins.destroy() }
            try await withTestEnds { client, macIdentity in
                #expect(pins.store.record(hostID: Self.hostID, publicKey: macIdentity.publicKeyBytes))
                let mac = try ScriptedMac(identity: macIdentity)
                defer { mac.stop() }
                let log = SessionLog()
                let session = ClientSession(identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store, onEvent: { log.record($0) })
                defer { session.disconnect() }
                try await body(mac, session, log)
            }
        }

        private func dial(_ session: ClientSession, _ mac: ScriptedMac, answering: Bool = true) async throws {
            let port = try #require(NWEndpoint.Port(rawValue: mac.port))
            let host = DiscoveredHost(
                id: Self.hostID, name: "Scripted Mac", endpoint: .hostPort(host: "127.0.0.1", port: port),
                protocolVersion: ProtocolInfo.version, interfaceCount: 1
            )
            let attempt = Task { await session.connect(to: .discovered(host), timeout: 10) }
            let link = try #require(await mac.nextConnection(), "the client never connected")
            if answering { try await greet(link, serverID: Self.hostID, alreadyPaired: true) }
            await attempt.value
            if answering { try #require(await waitUntil(within: 10) { session.isReady }, "the session did not reach ready") }
        }

        @Test func aCheckLeftByASessionThatEndedIsCancelledAndJudgesNothing() async throws {
            try await withRig { mac, session, log in
                try await dial(session, mac)
                session.verifyStillAnswering()
                let check = try #require(session.lock.withLock { session.tasks.answerCheck }, "the check was started with nothing kept to stop it")

                session.disconnect()
                await check.value

                #expect(check.isCancelled)
                #expect(session.phase == .disconnected)
                #expect(log.failure == nil, "the check of a session the person ended failed it afterwards: \(log.phases)")
            }
        }

        @Test func askingAgainReplacesTheCheckInsteadOfAddingOne() async throws {
            try await withRig { mac, session, _ in
                try await dial(session, mac)
                session.verifyStillAnswering()
                let first = try #require(session.lock.withLock { session.tasks.answerCheck }, "the check was started with nothing kept to stop it")
                session.verifyStillAnswering()
                let second = try #require(session.lock.withLock { session.tasks.answerCheck })

                #expect(first.isCancelled, "a second question left the first check running beside it")
                #expect(second != first)
                #expect(!second.isCancelled)
            }
        }

        @Test func theHandshakeDeadlineIsCancelledWhenTheAttemptEnds() async throws {
            try await withRig { mac, session, _ in
                try await dial(session, mac, answering: false)
                let deadline = try #require(session.lock.withLock { session.tasks.handshakeDeadline }, "the deadline was armed with nothing kept to stop it")

                session.disconnect()

                #expect(deadline.isCancelled)
            }
        }

        @Test func aMoveOntoTheRelayLeftWaitingByASessionThatEndedIsCancelledAndReportedOnce() async throws {
            try await withRig { mac, session, log in
                let relay = HeldRoutes()
                defer { relay.refuseAll() }
                session.relayRoutes = relay.routes
                session.relayAccess = RelayAccess(hostID: Self.hostID, entitlement: RelayEntitlement())
                try await dial(session, mac)
                session.carryOverToRelay(trigger: .networkChange)
                try #require(await waitUntil(within: 5) { relay.requests == 1 })
                let left = session.lock.withLock { session.tasks.carryOver }

                session.disconnect()
                relay.answerFirst(.failure(RelaySignallingError.timedOut))
                await left?.value

                #expect(left?.isCancelled == true, "the move was left waiting with nothing kept to stop it")
                #expect(log.handovers.map(\.outcome) == [.sessionEnded], "the relay's late refusal was reported for a move the ending had already settled")
                #expect(log.phases.last == .disconnected, "something was reported after the disconnect: \(log.phases)")
            }
        }

        @Test func aRouteThatArrivesAfterTheSessionEndedIsNotKept() async throws {
            try await withRig { mac, session, _ in
                let relay = HeldRoutes()
                defer { relay.refuseAll() }
                session.relayRoutes = relay.routes
                session.relayAccess = RelayAccess(hostID: Self.hostID, entitlement: RelayEntitlement())
                try await dial(session, mac)
                session.prepareRelayRoute()
                try #require(await waitUntil(within: 5) { relay.requests == 1 })
                let left = try #require(session.lock.withLock { session.tasks.relayPreparation }, "the route was asked for with nothing kept to stop it")

                session.disconnect()
                relay.answerFirst(.success(Self.route))
                await left.value

                #expect(left.isCancelled)
                #expect(session.lock.withLock { session.relayMove.prepared == nil }, "a route that arrived after the session ended was kept on it")
            }
        }
    }
}
