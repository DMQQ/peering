import Foundation
import Testing

@testable import RemoteCore

@Suite("Asking the relay for a session", .timeLimit(.minutes(1)))
struct RelaySignallingSessionTests {
    private func request(
        _ server: RelaySignallingServer,
        entitlement: RelayEntitlement = RelayEntitlement(),
        proof: RelayDeviceProof? = nil,
        deadline: TimeInterval = 10
    ) async throws -> RelaySession {
        try await RelaySignallingConnection.requestSession(
            at: server.url, hostID: "mac-1", clientID: "phone-1",
            entitlement: entitlement, clientProof: proof, deadline: deadline
        )
    }

    @Test func readyAnswerCarriesTheAddressTokensAndRemainingSeconds() async throws {
        let server = try await RelaySignallingServer { _ in [RelaySignallingServer.sessionReady(remainingSeconds: 900)] }
        defer { server.stop() }

        let session = try await request(server)

        #expect(session == RelaySession(
            controlHost: "203.0.113.5", controlPort: 4001, videoHost: "203.0.113.6", videoPort: 4002,
            controlToken: Data((0..<16).map { UInt8($0 * 0x11) }),
            videoToken: Data((0..<16).map { UInt8(0xFF - $0 * 0x11) }),
            remainingSeconds: 900
        ))
    }

    @Test func readyAnswerWithoutRemainingSecondsLeavesItNil() async throws {
        let server = try await RelaySignallingServer { _ in [RelaySignallingServer.sessionReady()] }
        defer { server.stop() }

        #expect(try await request(server).remainingSeconds == nil)
    }

    @Test func requestPutsTheExactConnectToHostJSONOnTheWire() async throws {
        let server = try await RelaySignallingServer { _ in [RelaySignallingServer.sessionReady()] }
        defer { server.stop() }
        let proof = RelayDeviceProof(publicKey: "04aa", signature: "3045", proofTime: 1_760_000_000)

        _ = try await request(
            server,
            entitlement: RelayEntitlement(plan: "pro", jwsRepresentation: "jws", apiKey: "key"),
            proof: proof
        )

        #expect(server.received.map(\.text) == [
            #"{"apiKey":"key","clientId":"phone-1","hostId":"mac-1","jwsRepresentation":"jws","plan":"pro","proof":"3045","proofTime":1760000000,"protocolVersion":\#(ProtocolInfo.version),"publicKey":"04aa","type":"connectToHost"}"#
        ])
    }

    @Test func requestWithoutEntitlementOrProofSendsOnlyTheIdentityFields() async throws {
        let server = try await RelaySignallingServer { _ in [RelaySignallingServer.sessionReady()] }
        defer { server.stop() }

        _ = try await request(server)

        #expect(server.received.first?.text
            == #"{"clientId":"phone-1","hostId":"mac-1","protocolVersion":\#(ProtocolInfo.version),"type":"connectToHost"}"#)
    }

    @Test func hostOfflineThrowsWithTheHostID() async throws {
        let server = try await RelaySignallingServer { _ in
            [RelaySignallingServer.json(["type": "hostOffline", "deviceId": "mac-1"])]
        }
        defer { server.stop() }

        await #expect(throws: RelaySignallingError.hostOffline("mac-1")) { try await request(server) }
    }

    @Test(arguments: ["quotaExceeded", "tooManySessions", "relayFull", "proofRequired", "proofInvalid", "unauthorized", "somethingNew"])
    func refusalCarriesTheRelaysCodeAndMessage(code: String) async throws {
        let server = try await RelaySignallingServer { _ in [RelaySignallingServer.error(code, "because \(code)")] }
        defer { server.stop() }

        await #expect(throws: RelaySignallingError.refused(code: RelayErrorCode(rawValue: code), message: "because \(code)")) {
            try await request(server)
        }
    }

    @Test func versionRefusalReadsAsAVersionMismatchWithBothNumbers() async throws {
        let server = try await RelaySignallingServer { _ in
            [RelaySignallingServer.error("version", "host speaks v3, client speaks v2")]
        }
        defer { server.stop() }

        do {
            _ = try await request(server)
            Issue.record("the relay refused, so the request must throw")
        } catch let error as RelaySignallingError {
            #expect(error.cause == .relayVersionMismatch(host: 3, client: 2))
        }
    }

    @Test func quotaRefusalReadsAsARefusalWithTheRelaysSentence() async throws {
        let server = try await RelaySignallingServer { _ in
            [RelaySignallingServer.error("quotaExceeded", "relay allowance exhausted for this period")]
        }
        defer { server.stop() }

        do {
            _ = try await request(server)
            Issue.record("the relay refused, so the request must throw")
        } catch let error as RelaySignallingError {
            #expect(error.cause == .relayRefused(message: "relay allowance exhausted for this period"))
        }
    }

    @Test func unrelatedMessagesBeforeTheAnswerAreSkipped() async throws {
        let server = try await RelaySignallingServer { _ in
            [
                RelaySignallingServer.json(["type": "pong"]),
                RelaySignallingServer.json(["type": "registered", "sessionTtlSeconds": 60]),
                RelaySignallingServer.json(["type": "peerAddress", "host": "198.51.100.1", "port": 9]),
                RelaySignallingServer.presence("mac-1", online: true),
                RelaySignallingServer.json(["type": "sessionEnded", "reason": "quota"]),
                RelaySignallingServer.json(["type": "relayRemaining", "remainingSeconds": 5]),
                RelaySignallingServer.json(["type": "activityRefused", "reason": "rejected"]),
                RelaySignallingServer.sessionReady(remainingSeconds: 7),
            ]
        }
        defer { server.stop() }

        #expect(try await request(server).remainingSeconds == 7)
    }

    @Test func garbageFromTheRelayFailsTheRequest() async throws {
        let server = try await RelaySignallingServer { _ in [.garbage] }
        defer { server.stop() }

        await #expect(throws: Error.self) { try await request(server) }
    }

    @Test func unknownMessageTypeFailsTheRequestAndReadsAsRelayUnavailable() async throws {
        let server = try await RelaySignallingServer { _ in [RelaySignallingServer.json(["type": "teleport"])] }
        defer { server.stop() }

        do {
            _ = try await request(server)
            Issue.record("an undecodable answer must throw")
        } catch {
            #expect(error as? RelayProtocolError == .unknownMessage("teleport"))
            #expect(ClientSession.FailureCause(error) == .relayUnavailable)
        }
    }

    @Test func aSessionTokenOfTheWrongLengthIsRefusedAsInvalid() async throws {
        let server = try await RelaySignallingServer { _ in
            [RelaySignallingServer.json([
                "type": "sessionReady", "controlHost": "h", "controlPort": 1, "videoHost": "h", "videoPort": 2,
                "controlToken": "0011", "videoToken": RelaySignallingServer.videoTokenHex,
            ])]
        }
        defer { server.stop() }

        await #expect(throws: RelayProtocolError.invalidToken) { try await request(server) }
    }

    @Test func theRelayClosingTheSocketFailsTheRequestInsteadOfHanging() async throws {
        let server = try await RelaySignallingServer { _ in [.close] }
        defer { server.stop() }

        let started = Date()
        await #expect(throws: Error.self) { try await request(server, deadline: 30) }
        #expect(Date().timeIntervalSince(started) < 20)
    }

    @Test func aSilentRelayTimesOutAtTheDeadlineAndTheSocketIsClosed() async throws {
        let server = try await RelaySignallingServer()
        defer { server.stop() }

        await #expect(throws: RelaySignallingError.timedOut) { try await request(server, deadline: 0.4) }
        #expect(await waitUntil(within: 5) { server.connectionsClosed == 1 })
    }

    @Test func cancellingTheTaskClosesTheSocket() async throws {
        let server = try await RelaySignallingServer()
        defer { server.stop() }

        let attempt = Task { try await request(server, deadline: 60) }
        #expect(await waitUntil(within: 5) { server.received.count == 1 })
        attempt.cancel()

        await #expect(throws: Error.self) { try await attempt.value }
        #expect(await waitUntil(within: 5) { server.connectionsClosed == 1 })
    }

    @Test func errorsDescribeThemselves() {
        #expect(RelaySignallingError.nonWebSocketResponse.errorDescription?.contains("WebSocket") == true)
        #expect(RelaySignallingError.hostOffline("x").errorDescription?.contains("not currently registered") == true)
        #expect(RelaySignallingError.refused(code: .unknown("c"), message: "m").errorDescription == "The relay refused the session: m")
        #expect(RelaySignallingError.unexpectedResponse.errorDescription?.contains("unexpected order") == true)
        #expect(RelaySignallingError.timedOut.errorDescription?.contains("did not answer") == true)
        #expect(RelayProtocolError.unknownMessage("t").errorDescription?.contains("t.") == true)
        #expect(RelayProtocolError.invalidToken.errorDescription?.contains("invalid session token") == true)
    }
}
