import CryptoKit
import Foundation
import Testing

@testable import RemoteCore

/// Runs a call once, on the thread that emitted the event it waits for: the session emits between reading the handshake state and writing the next one, so this lands a teardown exactly there.
private final class Interruption: @unchecked Sendable {
    /// Guards `pending`.
    private let lock = NSLock()
    private var pending: (matches: @Sendable (ClientSession.Event) -> Bool, action: @Sendable () -> Void)?

    func arm(at matches: @escaping @Sendable (ClientSession.Event) -> Bool, _ action: @escaping @Sendable () -> Void) {
        lock.withLock { pending = (matches, action) }
    }

    func offer(_ event: ClientSession.Event) {
        let action = lock.withLock { () -> (@Sendable () -> Void)? in
            guard let pending, pending.matches(event) else { return nil }
            self.pending = nil
            return pending.action
        }
        action?()
    }
}

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("A teardown that lands while a handshake frame is being handled")
    struct ClientHandshakeRace {
        private static let hostID = "racing-mac"
        private static let isHost: @Sendable (ClientSession.Event) -> Bool = { if case .host = $0 { true } else { false } }

        /// A session that has sent its hello to a scripted Mac. The Mac's answers are handed to `handle` by the test, on the test's thread, so the handler has finished when the call returns.
        private func withAwaitingSession(
            paired: Bool,
            _ body: (ScriptedMac, MacLink, ClientSession, SessionLog, Interruption, TestPins) async throws -> Void
        ) async throws {
            let pins = TestPins()
            defer { pins.destroy() }
            try await withTestEnds { client, macIdentity in
                if paired { #expect(pins.store.record(hostID: Self.hostID, publicKey: macIdentity.publicKeyBytes)) }
                let mac = try ScriptedMac(identity: macIdentity)
                defer { mac.stop() }
                let log = SessionLog()
                let interruption = Interruption()
                let session = ClientSession(identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store, onEvent: {
                    log.record($0)
                    interruption.offer($0)
                })
                defer { session.disconnect() }
                await session.connect(to: .address(host: "127.0.0.1", port: mac.port), timeout: 10)
                let link = try #require(await mac.nextConnection(), "the client never connected")
                _ = try await link.expect(.connectionRole)
                _ = try await link.expect(.clientHello)
                try await body(mac, link, session, log, interruption, pins)
            }
        }

        private func hello(alreadyPaired: Bool) throws -> Frame {
            Frame(kind: .serverHello, payload: try MessageCodec.encode(ServerHello.fixture(serverID: Self.hostID, alreadyPaired: alreadyPaired)))
        }

        @Test func aDisconnectWhileTheHelloIsHandledLeavesTheSessionDisconnected() async throws {
            try await withAwaitingSession(paired: true) { _, _, session, log, interruption, _ in
                interruption.arm(at: Self.isHost) { session.disconnect() }
                session.handle(try hello(alreadyPaired: true))

                #expect(!session.isReady, "a session the person hung up was made ready again")
                #expect(session.phase == .disconnected)
                #expect(!log.phases.contains(.ready), "ready was reported after the disconnect: \(log.phases)")
                #expect(session.lock.withLock { session.tasks.pings == nil && session.tasks.pictureWatch == nil }, "a torn-down session was left pinging")
            }
        }

        @Test func aDisconnectAsTheSessionBecomesReadyLeavesNothingRunning() async throws {
            try await withAwaitingSession(paired: true) { _, _, session, _, interruption, _ in
                interruption.arm(at: { if case .phase(.ready) = $0 { true } else { false } }) { session.disconnect() }
                session.handle(try hello(alreadyPaired: true))

                #expect(session.phase == .disconnected)
                #expect(session.lock.withLock { session.tasks.pings == nil && session.tasks.pictureWatch == nil }, "pings and the picture watch were started on a session already torn down")
            }
        }

        @Test func aFailureWhileTheHelloIsHandledIsNotFollowedByReady() async throws {
            try await withAwaitingSession(paired: true) { _, _, session, log, interruption, _ in
                interruption.arm(at: Self.isHost) { session.abandonBecauseNetworkLeft() }
                session.handle(try hello(alreadyPaired: true))

                #expect(!session.isReady, "a failed session was made ready again")
                #expect(session.phase == .failed("The network this connection used is gone."))
                #expect(log.phases.last == .failed("The network this connection used is gone."), "something was reported after the failure: \(log.phases)")
            }
        }

        @Test func aFailureDecidedAfterADisconnectIsNotReported() async throws {
            try await withAwaitingSession(paired: true) { _, _, session, log, _, _ in
                session.disconnect()
                session.fail(ClientSession.Failure.handshakeTimedOut)

                #expect(session.phase == .disconnected, "a failure was put over a session the person ended")
                #expect(session.failureReason == nil)
                #expect(log.phases.last == .disconnected, "a failure was reported after the disconnect: \(log.phases)")
            }
        }

        @Test func aFrameStillBeingHandledWhenTheSessionEndedCannotFailIt() async throws {
            try await withAwaitingSession(paired: true) { _, _, session, log, _, _ in
                session.disconnect()

                session.handleServerHello(Frame(kind: .pong))

                #expect(session.phase == .disconnected, "a frame taken up before the disconnect failed the session after it: \(log.phases)")
                #expect(session.failureReason == nil)
                #expect(log.phases.last == .disconnected)
            }
        }

        @Test func anErrorFrameHandledAsThePersonHangsUpIsNotReportedAsAFailure() async throws {
            try await withAwaitingSession(paired: true) { _, _, session, log, interruption, _ in
                session.handle(try hello(alreadyPaired: true))
                try #require(session.isReady)
                // The Mac having stopped is reported between taking the frame up and failing the session: the person hangs up right there.
                interruption.arm(at: { if case .hostStopped = $0 { true } else { false } }) { session.disconnect() }
                session.handle(Frame(kind: .error, payload: try MessageCodec.encode(ErrorPayload(code: ErrorPayload.hostStoppedCode, message: "Stopped."))))

                #expect(session.phase == .disconnected, "an error handled after the disconnect was put over it: \(log.phases)")
                #expect(session.failureReason == nil)
                #expect(log.phases.last == .disconnected)
            }
        }

        @Test func aHelloThatArrivesWhileThePhonesOwnIsBeingSentIsNotDropped() async throws {
            let pins = TestPins()
            defer { pins.destroy() }
            try await withTestEnds { client, macIdentity in
                #expect(pins.store.record(hostID: Self.hostID, publicKey: macIdentity.publicKeyBytes))
                let mac = try ScriptedMac(identity: macIdentity)
                defer { mac.stop() }
                let log = SessionLog()
                let interruption = Interruption()
                let session = ClientSession(identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store, onEvent: {
                    log.record($0)
                    interruption.offer($0)
                })
                defer { session.disconnect() }
                let answer = try hello(alreadyPaired: true)
                // The note is the last event before the hello goes out, and the router sees the hello on its way: the earliest moment the Mac's answer can exist.
                interruption.arm(at: { if case .note(let text) = $0 { text.hasPrefix("Connected over") } else { false } }) { [weak session] in
                    session?.connection()?.router = { [weak session] frame, _ in
                        if frame.kind == .clientHello { session?.handle(answer) }
                        return false
                    }
                }

                await session.connect(to: .address(host: "127.0.0.1", port: mac.port), timeout: 10)

                #expect(session.isReady, "the Mac's answer was dropped as if no hello had been sent: \(log.phases)")
                #expect(log.phases == [.connecting, .handshaking, .ready])
            }
        }

        @Test func aDisconnectAsAPairingBeginsLeavesTheSessionDisconnectedWithNoPairingOpened() async throws {
            try await withAwaitingSession(paired: false) { _, link, session, log, interruption, _ in
                interruption.arm(at: Self.isHost) { session.disconnect() }
                session.handle(try hello(alreadyPaired: false))

                #expect(session.phase == .disconnected)
                #expect(log.phases.last == .disconnected, "something was reported after the disconnect: \(log.phases)")
                #expect(session.lock.withLock { session.pairing == nil }, "a pairing was opened on a session the person hung up")
                #expect(await link.next(within: 0.5)?.kind != .pairCommit, "a commitment was sent for a session the person hung up")
            }
        }

        @Test func aDisconnectWhileThePairingResultIsHandledLeavesTheSessionDisconnected() async throws {
            try await withAwaitingSession(paired: false) { _, link, session, log, interruption, pins in
                link.sendHello(serverID: Self.hostID, alreadyPaired: false)
                _ = try await link.expect(.pairCommit)
                let ephemeral = P256.KeyAgreement.PrivateKey()
                let nonce = Data(repeating: 0x5A, count: 32)
                link.send(.pairCommit, PairingCommit(commitment: PairingSAS.commitment(ephemeralPublicKey: ephemeral.publicKey.x963Representation, nonce: nonce)))
                _ = try await link.expect(.pairReveal)
                link.send(.pairReveal, PairingReveal(ephemeralPublicKey: ephemeral.publicKey.x963Representation, nonce: nonce))
                try #require(await log.wait { $0.confirmingCode != nil }, "the comparison of digits was never reached")
                session.confirmPairing(accepted: true)
                _ = try await link.expect(.pairConfirm)

                interruption.arm(at: { if case .note("Paired and pinned.") = $0 { true } else { false } }) { session.disconnect() }
                session.handle(Frame(kind: .pairResult, payload: try MessageCodec.encode(PairResult(accepted: true))))

                #expect(pins.store.pin(for: Self.hostID) != nil, "the Mac accepted, so the pin stands whatever happened to this connection")
                #expect(!session.isReady, "a session the person hung up was made ready again")
                #expect(session.phase == .disconnected)
                #expect(!log.phases.contains(.ready), "ready was reported after the disconnect: \(log.phases)")
            }
        }
    }
}
