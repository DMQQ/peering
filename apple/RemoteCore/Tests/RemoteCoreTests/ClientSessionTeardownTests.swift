import Foundation
import Network
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("How a ready session ends")
    struct ClientSessionTeardown {
        private static let hostID = "teardown-mac"

        private func withReadySession(
            _ body: (MacLink, AnsweringMac, ClientSession, SessionLog) async throws -> Void
        ) async throws {
            let pins = TestPins()
            defer { pins.destroy() }
            try await withTestEnds { client, macIdentity in
                #expect(pins.store.record(hostID: Self.hostID, publicKey: macIdentity.publicKeyBytes))
                let mac = try ScriptedMac(identity: macIdentity)
                await mac.start()
                defer { mac.stop() }
                let log = SessionLog()
                let session = ClientSession(identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store, onEvent: { log.record($0) })
                defer { session.disconnect() }
                let port = try #require(NWEndpoint.Port(rawValue: mac.port))
                let host = DiscoveredHost(
                    id: Self.hostID, name: "Scripted Mac", endpoint: .hostPort(host: "127.0.0.1", port: port),
                    protocolVersion: ProtocolInfo.version, interfaceCount: 1
                )
                let attempt = Task { await session.connect(to: .discovered(host), timeout: 10) }
                let link = try #require(await mac.nextConnection(), "the client never connected")
                try await greet(link, serverID: Self.hostID, alreadyPaired: true)
                await attempt.value
                try #require(await log.wait { $0.isReady }, "the session did not reach ready: \(log.phases)")
                try await body(link, AnsweringMac(link, answersPings: true), session, log)
            }
        }

        private func failedPhases(_ log: SessionLog) -> [String] {
            log.phases.compactMap { if case .failed(let message) = $0 { return message } else { return nil } }
        }

        @Test func aMacThatReportsAnErrorAndThenHangsUpIsReportedFailedOnceWithItsOwnSentence() async throws {
            try await withReadySession { link, _, session, log in
                link.send(.error, ErrorPayload(code: "other", message: "Screen recording was turned off."))
                link.hangUp()

                #expect(await log.wait { $0.failure != nil })
                try await Task.sleep(for: .milliseconds(500))
                #expect(failedPhases(log) == ["Screen recording was turned off."], "the close was reported after the explanation: \(failedPhases(log))")
                #expect(session.failureReason == .hostReportedError)
            }
        }

        @Test func disconnectingTwiceIsHarmlessAndIsNeverAFailure() async throws {
            try await withReadySession { _, _, session, log in
                session.disconnect()
                session.disconnect()

                #expect(session.phase == .disconnected)
                #expect(!session.isReady)
                try await Task.sleep(for: .milliseconds(500))
                #expect(log.failure == nil, "a hand disconnect was reported as a failure: \(log.phases)")
                #expect(session.failureReason == nil)
            }
        }

        @Test func aPlainDisconnectSaysNoGoodbye() async throws {
            try await withReadySession { link, macSide, session, _ in
                session.disconnect()
                try await Task.sleep(for: .milliseconds(500))
                #expect(macSide.frames(.goodbye).isEmpty, "only the forget-the-token disconnect says goodbye")
                withExtendedLifetime(link) {}
            }
        }

        @Test func aSessionThePersonDisconnectedIsNotFailedByANetworkThatLeavesAfterwards() async throws {
            try await withReadySession { _, _, session, log in
                session.disconnect()
                session.abandonBecauseNetworkLeft()

                #expect(log.failure == nil, "a disconnect was followed by a failure card: \(log.phases)")
                #expect(session.phase == .disconnected)
            }
        }

        @Test func aFailedSessionThatIsDisconnectedEndsAsDisconnectedWithItsFailureStillRecorded() async throws {
            try await withReadySession { _, _, session, log in
                session.abandonBecauseNetworkLeft()
                try #require(await log.wait { $0.failure != nil })
                session.disconnect()

                #expect(session.phase == .disconnected)
                #expect(failedPhases(log) == ["The network this connection used is gone."])
            }
        }

        @Test func aGoodbyeFromTheMacIsNotSomethingTheClientActsOn() async throws {
            try await withReadySession { link, _, session, log in
                link.send(Frame(kind: .goodbye))
                try await Task.sleep(for: .milliseconds(500))
                #expect(session.isReady)
                #expect(log.failure == nil)
            }
        }

        @Test(.timeLimit(.minutes(1))) func aMacThatAnswersEveryPingButNeverDescribesThePictureIsAskedToResendThenRedialled() async throws {
            try await withReadySession { _, macSide, session, log in
                let redialled = await log.wait(within: 40) { $0.failure != nil }
                #expect(redialled, "a session with no picture for good was kept")

                #expect(log.failure == "The Mac is connected but sends no picture." || log.failure == "The picture stopped arriving.")
                #expect(session.failureReason == .videoLost)
                #expect(session.failureCause == .videoLost)
                let toggles = macSide.commands.compactMap { command -> Bool? in
                    if case .setVideoEnabled(let enabled) = command { return enabled } else { return nil }
                }
                #expect(toggles.starts(with: [false, true]), "the Mac was not asked to send the stream description again first: \(toggles)")
                #expect(macSide.commands.contains(.requestKeyframe) || log.failure == "The Mac is connected but sends no picture.")
            }
        }
    }
}
