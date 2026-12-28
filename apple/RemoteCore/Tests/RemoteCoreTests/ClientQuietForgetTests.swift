import CryptoKit
import Foundation
import Testing

@testable import RemoteCore

private final class Outcomes: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [PushTokenForgetOutcome] = []

    func record(_ outcome: PushTokenForgetOutcome) { lock.withLock { stored.append(outcome) } }
    var all: [PushTokenForgetOutcome] { lock.withLock { stored } }
}

extension ClientPairingTests {
    @Suite("A forget the Mac was told of, or was not")
    struct ForgetOutcomeTests {
        @Test func aReadySessionReportsTheMacWasToldAndTheMacGetsTheEmptyToken() async throws {
            let pins = TestPins()
            defer { pins.destroy() }

            try await withTestEnds { client, macIdentity in
                let hostID = "paired-mac"
                #expect(pins.store.record(hostID: hostID, publicKey: macIdentity.publicKeyBytes), "the pin could not be stored")
                let mac = try ScriptedMac(identity: macIdentity)
                await mac.start()
                defer { mac.stop() }

                let log = SessionLog()
                let session = ClientSession(
                    identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store, onEvent: { log.record($0) }
                )
                await session.connect(to: .address(host: "127.0.0.1", port: mac.port), timeout: 10)
                let link = try #require(await mac.nextConnection(), "the client never connected")
                _ = try await greet(link, serverID: hostID, alreadyPaired: true)
                #expect(await log.wait { $0.isReady }, "the session did not become ready")

                let outcomes = Outcomes()
                session.disconnectAfterForgettingPushToken { outcomes.record($0) }

                var forgotten = false
                while let frame = await link.next(within: 3) {
                    guard frame.kind == .terminalRequest,
                          let request = try? MessageCodec.decode(TerminalRequest.self, from: frame.payload),
                          case .registerPushToken(let token) = request else { continue }
                    forgotten = token.isEmpty
                    break
                }
                #expect(forgotten, "the Mac was never told to forget the token")
                #expect(await waitFor { outcomes.all == [.told] }, "the outcome was \(outcomes.all)")
            }
        }

        @Test func aSessionThatIsNotReadyReportsTheMacWasNotTold() async throws {
            let pins = TestPins()
            defer { pins.destroy() }

            try await withTestEnds { client, _ in
                let session = ClientSession(identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store, onEvent: { _ in })
                let outcomes = Outcomes()
                session.disconnectAfterForgettingPushToken { outcomes.record($0) }
                #expect(outcomes.all == [.notTold(.notReady)])
            }
        }
    }

    @Suite("The quiet connection that only delivers a forget")
    struct QuietForgetTests {
        @Test func itDeliversTheEmptyTokenAndGoodbyeAndRegistersNothingOrAsksForAPicture() async throws {
            let pins = TestPins()
            defer { pins.destroy() }

            try await withTestEnds { client, macIdentity in
                let hostID = "paired-mac"
                #expect(pins.store.record(hostID: hostID, publicKey: macIdentity.publicKeyBytes), "the pin could not be stored")
                let mac = try ScriptedMac(identity: macIdentity)
                await mac.start()
                defer { mac.stop() }

                let session = ClientSession(identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store, onEvent: { _ in })
                let delivery = Task { await session.forgetPushTokenQuietly(on: .address(host: "127.0.0.1", port: mac.port), timeout: 10) }
                let link = try #require(await mac.nextConnection(), "the client never connected")
                let hello = try await greet(link, serverID: hostID, alreadyPaired: true)
                #expect(hello.readsWallpaper == nil && hello.readsHostSettings == nil, "a connection that shows nothing must not ask for the wallpaper or the settings")
                #expect(hello.supportsDirectCandidates == nil, "a connection that lasts a moment must not start a path probe")

                var sawEmptyForget = false
                var sawGoodbye = false
                var goodbyeBeforeForget = false
                var strayKinds: [MessageKind] = []
                var strayTokens = 0
                // Read to the end: the forget and the goodbye travel on different streams and may arrive in either order.
                while let frame = await link.next(within: 2) {
                    if frame.kind == .goodbye { sawGoodbye = true; goodbyeBeforeForget = !sawEmptyForget; continue }
                    if frame.kind == .terminalRequest,
                       let request = try? MessageCodec.decode(TerminalRequest.self, from: frame.payload),
                       case .registerPushToken(let token) = request {
                        if token.isEmpty { sawEmptyForget = true } else { strayTokens += 1 }
                    } else if frame.kind != .command {
                        strayKinds.append(frame.kind)
                    }
                }
                #expect(sawEmptyForget, "the Mac was never told to forget the token")
                #expect(sawGoodbye, "the connection left without saying goodbye")
                #expect(!goodbyeBeforeForget, "the goodbye overtook the forget, which the Mac would have dropped with the connection")
                #expect(strayTokens == 0, "the connection registered a token while removing one")
                #expect(strayKinds.isEmpty, "the connection sent \(strayKinds) as well")
                #expect(await delivery.value == .told)
            }
        }

        /// A quiet dial to `mac` with no pin stored, left thirty seconds so only the session's own outcome can end the wait early.
        private func quietDial(
            _ body: (ScriptedMac, ClientSession, Task<PushTokenForgetOutcome, Never>) async throws -> Void
        ) async throws {
            let pins = TestPins()
            defer { pins.destroy() }
            try await withTestEnds { client, macIdentity in
                let mac = try ScriptedMac(identity: macIdentity)
                await mac.start()
                defer { mac.stop() }
                let session = ClientSession(identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store, onEvent: { _ in })
                let port = mac.port
                try await body(mac, session, Task { await session.forgetPushTokenQuietly(on: .address(host: "127.0.0.1", port: port), timeout: 30) })
            }
        }

        @Test func aMacThatHangsUpBeforeGreetingIsReportedNotToldWithoutWaitingOutTheTimeout() async throws {
            try await quietDial { mac, session, delivery in
                let began = ContinuousClock.now
                let link = try #require(await mac.nextConnection(), "the client never connected")
                link.hangUp()

                #expect(await delivery.value == .notTold(.couldNotConnect))
                #expect(ContinuousClock.now - began < .seconds(15), "the failure was not noticed until the timeout")
                #expect(session.phase == .disconnected)
            }
        }

        @Test func aMacThatWantsACodeComparedIsReportedNotToldWithoutWaitingOutTheTimeout() async throws {
            try await quietDial { mac, session, delivery in
                let began = ContinuousClock.now
                let link = try #require(await mac.nextConnection(), "the client never connected")
                try await greet(link, serverID: "unpaired-mac", alreadyPaired: false)
                _ = try await link.expect(.pairCommit)
                let ephemeral = P256.KeyAgreement.PrivateKey()
                let nonce = Data(repeating: 7, count: 32)
                link.send(.pairCommit, PairingCommit(commitment: PairingSAS.commitment(ephemeralPublicKey: ephemeral.publicKey.x963Representation, nonce: nonce)))
                _ = try await link.expect(.pairReveal)
                link.send(.pairReveal, PairingReveal(ephemeralPublicKey: ephemeral.publicKey.x963Representation, nonce: nonce))

                #expect(await delivery.value == .notTold(.couldNotConnect), "nobody is there to compare a code for a connection that shows nothing")
                #expect(ContinuousClock.now - began < .seconds(15), "the code was waited on until the timeout")
                #expect(session.phase == .disconnected)
            }
        }

        @Test func aMacThatConnectsAndNeverGreetsIsGivenUpOnAtTheTimeout() async throws {
            let pins = TestPins()
            defer { pins.destroy() }

            try await withTestEnds { client, macIdentity in
                let mac = try ScriptedMac(identity: macIdentity)
                await mac.start()
                defer { mac.stop() }
                let session = ClientSession(identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store, onEvent: { _ in })
                let began = ContinuousClock.now

                let outcome = await session.forgetPushTokenQuietly(on: .address(host: "127.0.0.1", port: mac.port), timeout: 1)

                #expect(outcome == .notTold(.couldNotConnect))
                let took = ContinuousClock.now - began
                // The handshake's own deadline is fifteen seconds: ending well inside it is the quiet dial's timeout at work.
                #expect(took >= .seconds(1) && took < .seconds(10), "gave up after \(took)")
                #expect(session.phase == .disconnected)
            }
        }

        @Test func aMacNobodyAnswersForIsReportedNotTold() async throws {
            let pins = TestPins()
            defer { pins.destroy() }

            try await withTestEnds { client, _ in
                let session = ClientSession(identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store, onEvent: { _ in })
                let outcome = await session.forgetPushTokenQuietly(on: .address(host: "127.0.0.1", port: 9), timeout: 2)
                #expect(outcome == .notTold(.couldNotConnect))
            }
        }
    }
}

private func waitFor(within seconds: TimeInterval = 5, _ condition: () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(seconds)
    while Date() < deadline {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return condition()
}
