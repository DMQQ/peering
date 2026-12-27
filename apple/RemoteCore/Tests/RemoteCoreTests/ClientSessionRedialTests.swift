import CryptoKit
import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("A session is one dial, and a second dial takes a second session")
    struct ClientSessionRedial {
        private static let hostID = "redial-mac"
        private static let busy = ClientSession.Phase.failed(ClientSession.Failure.busy.errorDescription ?? "")

        /// A scripted Mac and a way to make any number of sessions of one phone toward it.
        private func withRig(
            paired: Bool,
            _ body: (ScriptedMac, () -> (ClientSession, SessionLog), SelfSignedIdentity) async throws -> Void
        ) async throws {
            let pins = TestPins()
            defer { pins.destroy() }
            try await withTestEnds { client, macIdentity in
                if paired { #expect(pins.store.record(hostID: Self.hostID, publicKey: macIdentity.publicKeyBytes)) }
                let mac = try ScriptedMac(identity: macIdentity)
                defer { mac.stop() }
                let made = MadeSessions()
                defer { made.disconnectAll() }
                try await body(mac, {
                    let log = SessionLog()
                    let session = ClientSession(identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store, onEvent: { log.record($0) })
                    made.add(session)
                    return (session, log)
                }, macIdentity)
            }
        }

        private func dial(_ mac: ScriptedMac, _ session: ClientSession, alreadyPaired: Bool) async throws -> MacLink {
            await session.connect(to: .address(host: "127.0.0.1", port: mac.port), timeout: 10)
            let link = try #require(await mac.nextConnection(), "the client never connected")
            try await greet(link, serverID: Self.hostID, alreadyPaired: alreadyPaired)
            return link
        }

        @Test func whatTheMacSaidOutlivesADrop() async throws {
            try await withRig(paired: true) { mac, makeSession, macIdentity in
                let (session, log) = makeSession()
                let link = try await dial(mac, session, alreadyPaired: true)
                try #require(await log.wait { $0.isReady }, "the session did not reach ready: \(log.phases)")
                let catalog = CaptureCatalog(displays: [CaptureSourceDescriptor(kind: .display, title: "Built-in", source: .display(1), pixelSize: CGSize(width: 100, height: 50))])
                link.send(.catalog, catalog)
                try #require(await waitUntil(within: 5) { session.catalog == catalog })

                link.hangUp()
                try #require(await log.wait { $0.failure != nil })
                #expect(session.serverHello?.serverID == Self.hostID, "the app reads the hello of a session that dropped")
                #expect(session.catalog == catalog)
                #expect(session.serverKey == macIdentity.publicKeyBytes)
            }
        }

        @Test func aSessionThatDroppedDoesNotDialAgainAndKeepsWhatItFailedWith() async throws {
            try await withRig(paired: true) { mac, makeSession, _ in
                let (session, log) = makeSession()
                let link = try await dial(mac, session, alreadyPaired: true)
                try #require(await log.wait { $0.isReady }, "the session did not reach ready: \(log.phases)")
                link.hangUp()
                try #require(await log.wait { $0.failure != nil })
                let failed = session.phase
                let reason = session.failureReason
                try #require(reason != nil)

                await session.connect(to: .address(host: "127.0.0.1", port: mac.port), timeout: 10)

                #expect(log.phases.last == Self.busy, "the second connect was not told the session is spent: \(log.phases)")
                #expect(session.phase == failed, "the refusal replaced how the session ended")
                #expect(session.failureReason == reason)
                #expect(session.serverHello?.serverID == Self.hostID, "the refusal cost the hello of the session that dropped")
                #expect(await mac.nextConnection(within: 1) == nil, "a session that had ended dialled again")
            }
        }

        @Test func aSessionThatWasDisconnectedDoesNotDialAgain() async throws {
            try await withRig(paired: true) { mac, makeSession, _ in
                let (session, log) = makeSession()
                _ = try await dial(mac, session, alreadyPaired: true)
                try #require(await log.wait { $0.isReady }, "the session did not reach ready: \(log.phases)")
                session.disconnect()

                await session.connect(to: .address(host: "127.0.0.1", port: mac.port), timeout: 10)

                #expect(log.phases.last == Self.busy, "the second connect was not told the session is spent: \(log.phases)")
                #expect(session.phase == .disconnected)
                #expect(session.failureReason == nil)
                #expect(await mac.nextConnection(within: 1) == nil, "a session the person ended dialled again")
            }
        }

        @Test func aSessionDisconnectedBeforeItsDialNeverDials() async throws {
            try await withRig(paired: true) { mac, makeSession, _ in
                let (session, log) = makeSession()
                session.disconnect()

                await session.connect(to: .address(host: "127.0.0.1", port: mac.port), timeout: 10)

                #expect(session.phase == .disconnected)
                #expect(!log.phases.contains(.connecting), "a session ended before its dial began one anyway: \(log.phases)")
                #expect(await mac.nextConnection(within: 1) == nil, "a session ended before its dial reached the Mac")
            }
        }

        @Test func aSecondSessionReachesTheMacTheFirstOneDroppedFrom() async throws {
            try await withRig(paired: true) { mac, makeSession, _ in
                let (first, firstLog) = makeSession()
                let link = try await dial(mac, first, alreadyPaired: true)
                try #require(await firstLog.wait { $0.isReady }, "the first session did not reach ready: \(firstLog.phases)")
                link.hangUp()
                try #require(await firstLog.wait { $0.failure != nil })

                let (second, secondLog) = makeSession()
                _ = try await dial(mac, second, alreadyPaired: true)

                #expect(await secondLog.wait { $0.isReady }, "the second session did not reach ready: \(secondLog.phases)")
                #expect(secondLog.phases == [.connecting, .handshaking, .ready])
                #expect(second.failureReason == nil)
                #expect(first.failureReason != nil, "the second dial cleared what the first session failed with")
            }
        }

        @Test func aPairingThatIsHungUpLeavesNoneOfItsSecretsOnTheSession() async throws {
            try await withRig(paired: false) { mac, makeSession, _ in
                let (session, log) = makeSession()
                let link = try await dial(mac, session, alreadyPaired: false)
                _ = try await link.expect(.pairCommit)
                let ephemeral = P256.KeyAgreement.PrivateKey()
                let nonce = Data(repeating: 0x5A, count: 32)
                link.send(.pairCommit, PairingCommit(commitment: PairingSAS.commitment(ephemeralPublicKey: ephemeral.publicKey.x963Representation, nonce: nonce)))
                _ = try await link.expect(.pairReveal)
                link.send(.pairReveal, PairingReveal(ephemeralPublicKey: ephemeral.publicKey.x963Representation, nonce: nonce))
                try #require(await log.wait { $0.confirmingCode != nil }, "the comparison of digits was never reached")
                try #require(session.lock.withLock { session.pairing != nil })

                session.disconnect()

                #expect(session.lock.withLock { session.pairing == nil }, "the key and transcript of a pairing nobody finished were kept")
            }
        }
    }
}

/// The sessions a test made, so each is ended when the test is.
final class MadeSessions: @unchecked Sendable {
    /// Guards `sessions`.
    private let lock = NSLock()
    private var sessions: [ClientSession] = []

    func add(_ session: ClientSession) { lock.withLock { sessions.append(session) } }

    func disconnectAll() {
        for session in lock.withLock({ sessions }) { session.disconnect() }
    }
}
