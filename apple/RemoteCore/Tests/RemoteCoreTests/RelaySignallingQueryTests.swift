import Foundation
import Testing

@testable import RemoteCore

@Suite("Asking the relay what is left and who is online", .timeLimit(.minutes(1)))
struct RelaySignallingQueryTests {
    private func remaining(
        _ server: RelaySignallingServer, proof: RelayDeviceProof? = nil, deadline: TimeInterval = 10
    ) async -> RelayRemainingAnswer? {
        await RelaySignallingConnection.relayRemaining(
            at: server.url, hostID: "mac-1", clientID: "phone-1",
            entitlement: RelayEntitlement(plan: "pro", jwsRepresentation: "jws", apiKey: "key"),
            clientProof: proof, deadline: deadline
        )
    }

    private func remainingReply(_ seconds: UInt64?) -> RelaySignallingServer.Reply {
        var fields: [String: Any] = ["type": "relayRemaining"]
        if let seconds { fields["remainingSeconds"] = seconds }
        return RelaySignallingServer.json(fields)
    }

    @Test func remainingSecondsAreReturned() async throws {
        let reply = remainingReply(1_800)
        let server = try await RelaySignallingServer { _ in [reply] }
        defer { server.stop() }

        #expect(await remaining(server) == .seconds(1_800))
    }

    @Test func anAbsentFieldMeansAnUnmeteredPlan() async throws {
        let reply = remainingReply(nil)
        let server = try await RelaySignallingServer { _ in [reply] }
        defer { server.stop() }

        #expect(await remaining(server) == .unlimited)
    }

    @Test func anErrorAnswerGivesNil() async throws {
        let server = try await RelaySignallingServer { _ in [RelaySignallingServer.error("badRequest")] }
        defer { server.stop() }

        #expect(await remaining(server) == nil)
    }

    @Test func fourUnrelatedRepliesGiveNilEvenIfTheAnswerFollows() async throws {
        let answer = remainingReply(5)
        let server = try await RelaySignallingServer { _ in
            Array(repeating: RelaySignallingServer.json(["type": "pong"]), count: 4) + [answer]
        }
        defer { server.stop() }

        #expect(await remaining(server) == nil)
    }

    @Test func theAnswerAfterThreeUnrelatedRepliesStillLands() async throws {
        let answer = remainingReply(5)
        let server = try await RelaySignallingServer { _ in
            Array(repeating: RelaySignallingServer.json(["type": "pong"]), count: 3) + [answer]
        }
        defer { server.stop() }

        #expect(await remaining(server) == .seconds(5))
    }

    @Test func silenceGivesNilAtTheDeadline() async throws {
        let server = try await RelaySignallingServer()
        defer { server.stop() }

        let call = Task { await remaining(server, deadline: 0.3) }
        let finished = LockedFlag()
        Task {
            _ = await call.value
            finished.set()
        }
        let returned = await waitUntil(within: 3) { finished.value }
        #expect(returned, "relayRemaining must give up at its deadline; it is still waiting in receive()")

        server.stop()
        #expect(await call.value == nil)
    }

    @Test func aSocketThatClosesGivesNil() async throws {
        let server = try await RelaySignallingServer { _ in [.close] }
        defer { server.stop() }

        #expect(await remaining(server) == nil)
    }

    @Test func requestCarriesTheHostClientPlanFieldsAndProofExactly() async throws {
        let reply = remainingReply(1)
        let server = try await RelaySignallingServer { _ in [reply] }
        defer { server.stop() }

        _ = await remaining(server, proof: RelayDeviceProof(publicKey: "04aa", signature: "3045", proofTime: 9))

        #expect(server.received.map(\.text) == [
            #"{"apiKey":"key","clientId":"phone-1","hostId":"mac-1","jwsRepresentation":"jws","plan":"pro","proof":"3045","proofTime":9,"publicKey":"04aa","type":"relayRemaining"}"#
        ])
    }

    private func presence(_ server: RelaySignallingServer, _ ids: [String]) async -> (presence: [String: Bool], reachable: Bool) {
        await RelaySignallingConnection.hostPresence(at: server.url, hostIDs: ids)
    }

    @Test func everyMacAnsweredIsInTheResult() async throws {
        let server = try await RelaySignallingServer { message in
            [RelaySignallingServer.presence(message.string("hostId") ?? "", online: message.string("hostId") == "a")]
        }
        defer { server.stop() }

        let result = await presence(server, ["a", "b", "c"])

        #expect(result.presence == ["a": true, "b": false, "c": false])
        #expect(result.reachable)
        #expect(server.received.map(\.text) == [
            #"{"hostId":"a","type":"hostPresence"}"#, #"{"hostId":"b","type":"hostPresence"}"#,
            #"{"hostId":"c","type":"hostPresence"}"#,
        ])
    }

    @Test func aMacTheRelayNeverAnsweredForIsMissingFromTheResult() async throws {
        let server = try await RelaySignallingServer { message in
            message.string("hostId") == "b"
                ? [.close]
                : [RelaySignallingServer.presence(message.string("hostId") ?? "", online: true)]
        }
        defer { server.stop() }

        let result = await presence(server, ["a", "b"])

        #expect(result.presence["a"] == true)
        #expect(result.presence["b"] == nil)
        #expect(result.reachable)
    }

    @Test func anErrorAnswerEndsTheWaitWithWhatIsKnown() async throws {
        let server = try await RelaySignallingServer { message in
            message.string("hostId") == "a"
                ? [RelaySignallingServer.presence("a", online: true)]
                : [RelaySignallingServer.error("badRequest")]
        }
        defer { server.stop() }

        let result = await presence(server, ["a", "b"])

        #expect(result.presence == ["a": true])
        #expect(result.reachable)
    }

    @Test func unrelatedRepliesAreSkippedUntilTheAnswersArrive() async throws {
        let server = try await RelaySignallingServer { message in
            [RelaySignallingServer.json(["type": "pong"]), RelaySignallingServer.presence(message.string("hostId") ?? "", online: true)]
        }
        defer { server.stop() }

        let result = await presence(server, ["a"])

        #expect(result.presence == ["a": true])
    }

    @Test func aRelayThatIsDownIsNotReachable() async throws {
        let server = try await RelaySignallingServer()
        let url = server.url
        server.stop()

        let result = await RelaySignallingConnection.hostPresence(at: url, hostIDs: ["a"])

        #expect(result.presence.isEmpty)
        #expect(!result.reachable)
    }

    @Test func aRelayThatClosesBeforeAnsweringIsNotReachable() async throws {
        let server = try await RelaySignallingServer { _ in [.close] }
        defer { server.stop() }

        let result = await presence(server, ["a"])

        #expect(result.presence.isEmpty)
        #expect(!result.reachable)
    }

    @Test func anEmptyListReturnsAtOnceWithoutAConnection() async throws {
        let server = try await RelaySignallingServer()
        defer { server.stop() }

        let result = await presence(server, [])

        #expect(result.presence.isEmpty)
        #expect(result.reachable)
        #expect(server.connectionsAccepted == 0)
    }

    @Test func cancellingAPresenceCheckClosesTheSocket() async throws {
        let server = try await RelaySignallingServer()
        defer { server.stop() }

        let check = Task { await presence(server, ["a"]) }
        #expect(await waitUntil(within: 5) { server.received.count == 1 })
        check.cancel()

        let result = await check.value
        #expect(result.presence.isEmpty)
        #expect(await waitUntil(within: 5) { server.connectionsClosed == 1 })
    }

    private func discover(_ server: RelaySignallingServer, attempts: Int = 3) async throws -> RelayPeerAddress? {
        try await RelaySignallingConnection.discoverPeer(
            at: server.url, videoToken: Data([0x00, 0xAB]), attempts: attempts, interval: .milliseconds(1), deadline: 10
        )
    }

    @Test func peerDiscoverySendsTheTokenAsHexAndReturnsTheAddress() async throws {
        let server = try await RelaySignallingServer { _ in
            [RelaySignallingServer.json(["type": "peerAddress", "host": "198.51.100.7", "port": 5000])]
        }
        defer { server.stop() }

        #expect(try await discover(server) == RelayPeerAddress(host: "198.51.100.7", port: 5000))
        #expect(server.received.map(\.text) == [#"{"type":"requestPeerAddress","videoToken":"00ab"}"#])
    }

    @Test func anUnknownPeerIsAskedAgainThenGivesNilWhenAttemptsRunOut() async throws {
        let server = try await RelaySignallingServer { _ in [RelaySignallingServer.error("peerAddressUnknown")] }
        defer { server.stop() }

        let answer = await Task { try await discover(server, attempts: 1) }.result

        #expect((try? answer.get()) == .some(nil))
    }

    @Test func anyOtherErrorRefusesPeerDiscovery() async throws {
        let server = try await RelaySignallingServer { _ in [RelaySignallingServer.error("badToken", "nope")] }
        defer { server.stop() }

        await #expect(throws: RelaySignallingError.refused(code: .unknown("badToken"), message: "nope")) { try await discover(server) }
    }

    @Test func aSessionAnswerToAPeerQuestionIsOutOfOrder() async throws {
        let server = try await RelaySignallingServer { _ in [RelaySignallingServer.sessionReady()] }
        defer { server.stop() }

        await #expect(throws: RelaySignallingError.unexpectedResponse) { try await discover(server) }
    }

    @Test func silenceDuringPeerDiscoveryTimesOut() async throws {
        let server = try await RelaySignallingServer()
        defer { server.stop() }

        await #expect(throws: RelaySignallingError.timedOut) {
            try await RelaySignallingConnection.discoverPeer(at: server.url, videoToken: Data([1]), deadline: 0.3)
        }
    }
}

private final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var flag = false

    var value: Bool { lock.withLock { flag } }
    func set() { lock.withLock { flag = true } }
}

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain key this mints.
    @Suite("A session with no relay access does not ask the relay")
    struct RelayRemainingWithoutAccessTests {
        @Test func askingWithoutRelayAccessGivesNilWithoutAConnection() async throws {
            try await withIdentity(role: .client, commonName: "Test iPhone") { identity in
                let session = ClientSession(
                    identity: identity, clientID: "phone-1", clientName: "Test", pins: TestPins().store, onEvent: { _ in }
                )
                #expect(await session.askRelayRemaining() == nil)
            }
        }
    }
}
