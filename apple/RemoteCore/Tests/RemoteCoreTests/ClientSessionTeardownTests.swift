import Foundation
import Network
import Testing

@testable import RemoteCore

/// What a preview request's stream yielded, and whether it has ended.
private final class PreviewEnding: @unchecked Sendable {
    /// Guards `failures` and `finished`.
    private let lock = NSLock()
    private var failures: [PreviewFailure] = []
    private var finished = false

    var reasons: [PreviewFailure] { lock.withLock { failures } }
    var isFinished: Bool { lock.withLock { finished } }

    func add(_ event: PreviewProxyEvent) {
        if case .failure(_, let reason) = event { lock.withLock { failures.append(reason) } }
    }

    func finish() { lock.withLock { finished = true } }
}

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

        @Test func aDisconnectIsReportedOnce() async throws {
            try await withReadySession { _, _, session, log in
                session.disconnect()

                #expect(log.phases.filter { $0 == .disconnected }.count == 1, "one disconnect was reported as \(log.phases)")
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

        @Test func disconnectingEndsAPreviewRequestThatWasStillOpen() async throws {
            try await withReadySession { _, _, session, _ in
                let events = session.fetchPreview(port: 3000, method: "GET", target: "/", headers: [], body: nil)
                let seen = PreviewEnding()
                let reader = Task {
                    for await event in events { seen.add(event) }
                    seen.finish()
                }
                defer { reader.cancel() }

                session.disconnect()

                #expect(await waitUntil(within: 5) { seen.isFinished }, "the request was left waiting on a session that is gone")
                #expect(seen.reasons == [.disconnected])
            }
        }

        @Test func disconnectingWhileASessionMovesOntoTheRelayReportsTheMoveAsEndedWithTheSession() async throws {
            try await withReadySession { _, _, session, log in
                // A route to a port nothing answers on, so the move can only still be under way.
                let nowhere = RelaySession(
                    controlHost: "127.0.0.1", controlPort: 9, videoHost: "127.0.0.1", videoPort: 9,
                    controlToken: Data(repeating: 1, count: 16), videoToken: Data(repeating: 1, count: 16), remainingSeconds: nil
                )
                session.relayRoutes = FakeRelayRoutes().routes { nowhere }
                session.relayAccess = RelayAccess(hostID: Self.hostID, entitlement: RelayEntitlement())
                session.carryOverToRelay(trigger: .networkChange)

                session.disconnect()

                #expect(log.handovers.map(\.outcome) == [.sessionEnded], "a move the disconnect cut short was never reported")
                #expect(log.phases.last == .disconnected)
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

        @Test(.timeLimit(.minutes(2))) func aMacThatAnswersEveryPingButNeverDescribesThePictureIsWaitedForThenFailedOnceWithItsOwnCause() async throws {
            try await withReadySession { _, macSide, session, log in
                let endedEarly = await log.wait(within: VideoConfigWatch.patience - 10) { $0.failure != nil }
                #expect(!endedEarly, "a connected Mac that was only slow to send its screen was dropped: \(log.failure ?? "")")

                let gaveUp = await log.wait(within: 25) { $0.failure != nil }
                #expect(gaveUp, "a session with no picture for good was kept")
                #expect(failedPhases(log) == ["The Mac is connected but is not sending its screen."])
                #expect(session.failureReason == .videoLost)
                #expect(session.failureCause == .pictureNeverStarted)
                let toggles = macSide.commands.compactMap { command -> Bool? in
                    if case .setVideoEnabled(let enabled) = command { return enabled } else { return nil }
                }
                #expect(toggles == [false, true, false, true, false, true], "the Mac was not asked three times to send the stream description again: \(toggles)")
                #expect(!macSide.commands.contains(.requestKeyframe), "a keyframe was asked of a stream the Mac never described")
            }
        }

        @Test(.timeLimit(.minutes(1))) func aMacThatDescribesItsStreamAfterTwentySecondsIsWaitedForWithoutARedial() async throws {
            try await withReadySession { link, macSide, session, log in
                let endedEarly = await log.wait(within: 20) { $0.failure != nil }
                #expect(!endedEarly, "a connected Mac that was only slow to send its screen was dropped: \(log.failure ?? "")")

                let config = VideoStreamConfig(sourceID: "display:1", codec: .h264, pixelWidth: 640, pixelHeight: 480, parameterSets: [Data([1, 2, 3]), Data([4, 5])])
                let picture = EncodedVideoFrame(
                    isKeyframe: true, pixelWidth: 640, pixelHeight: 480,
                    presentationTime: VideoTimestamp(value: 90, timescale: 90), data: Data([9, 8, 7])
                )
                link.send(.videoConfig, config)
                link.send(Frame(kind: .videoFrame, payload: picture.encoded()))

                let arrived = await log.wait { log in
                    log.all.contains { if case .video(.frame) = $0 { return true } else { return false } }
                }
                #expect(arrived, "the picture the Mac sent in the end never reached the app")
                #expect(log.all.contains { if case .video(.config(let described)) = $0 { return described == config } else { return false } })
                #expect(session.isReady)
                #expect(log.failure == nil)
                // Two by the rule (at 3 and 9 s); a third is due at 21 s, which a loaded machine can reach before this test sends.
                let asks = session.videoDeliveryRecord.descriptionAsks
                #expect(asks == 2 || asks == 3, "the asks were not spaced out: \(macSide.commands)")
                #expect(!macSide.commands.contains(.requestKeyframe), "a keyframe was asked of a stream the Mac had not described")
            }
        }
    }
}
