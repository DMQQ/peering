import Foundation
import Testing

@testable import RemoteCore

private final class Finished: @unchecked Sendable {
    private let lock = NSLock()  // guards done
    private var done = false
    func set() { lock.withLock { done = true } }
    var value: Bool { lock.withLock { done } }
}

/// Runs `body` unstructured so a call that never returns fails this test instead of stalling the suite.
private func returnsWithin<T: Sendable>(
    _ seconds: TimeInterval, _ server: RelaySignallingServer, _ body: @escaping @Sendable () async -> T
) async -> T? {
    let call = Task { await body() }
    let finished = Finished()
    Task {
        _ = await call.value
        finished.set()
    }
    let returned = await waitUntil(within: seconds) { finished.value }
    server.stop()
    return returned ? await call.value : nil
}

@Suite("A relay that accepts the socket and then says nothing", .timeLimit(.minutes(1)))
struct RelaySignallingSilenceTests {
    @Test func presenceGivesUpAtItsDeadlineAndKeepsWhatWasHeard() async throws {
        let server = try await RelaySignallingServer { message in
            message.string("hostId") == "a" ? [RelaySignallingServer.presence("a", online: true)] : []
        }

        let result = await returnsWithin(4, server) {
            await RelaySignallingConnection.hostPresence(at: server.url, hostIDs: ["a", "b"], deadline: 1.5)
        }

        let answer = try #require(result, "hostPresence must give up at its deadline")
        #expect(answer.presence == ["a": true])
        #expect(answer.reachable)
    }

    @Test func presenceFromACompletelySilentRelayIsUnreachable() async throws {
        let server = try await RelaySignallingServer()

        let result = await returnsWithin(3, server) {
            await RelaySignallingConnection.hostPresence(at: server.url, hostIDs: ["a"], deadline: 0.3)
        }

        let answer = try #require(result, "hostPresence must give up at its deadline")
        #expect(answer.presence.isEmpty)
        #expect(!answer.reachable)
    }

    @Test func peerDiscoveryTimesOutOnSilence() async throws {
        let server = try await RelaySignallingServer()

        let outcome = await returnsWithin(3, server) { () -> RelaySignallingError? in
            do {
                _ = try await RelaySignallingConnection.discoverPeer(at: server.url, videoToken: Data([1]), deadline: 0.3)
                return nil
            } catch { return error as? RelaySignallingError }
        }

        #expect(outcome == .some(.timedOut))
    }

    @Test func sessionRequestTimesOutOnSilence() async throws {
        let server = try await RelaySignallingServer()

        let outcome = await returnsWithin(3, server) { () -> RelaySignallingError? in
            do {
                _ = try await RelaySignallingConnection.requestSession(
                    at: server.url, hostID: "mac-1", clientID: "phone-1", deadline: 0.3
                )
                return nil
            } catch { return error as? RelaySignallingError }
        }

        #expect(outcome == .some(.timedOut))
    }
}

extension ClientPairingTests {
    @Suite("Referral calls against a silent relay", .timeLimit(.minutes(1)))
    struct RelaySignallingReferralSilenceTests {
        @Test func referralStatusTimesOutOnSilence() async throws {
            try await withIdentity(role: .client, commonName: "Test iPhone") { identity in
                let server = try await RelaySignallingServer()

                let outcome = await returnsWithin(3, server) { () -> RelaySignallingError? in
                    do {
                        _ = try await RelaySignallingConnection.referralStatus(
                            at: server.url, clientID: "phone-1", identity: identity, deadline: 0.3
                        )
                        return nil
                    } catch { return error as? RelaySignallingError }
                }

                #expect(outcome == .some(.timedOut))
            }
        }

        @Test func redeemReferralTimesOutOnSilence() async throws {
            try await withIdentity(role: .client, commonName: "Test iPhone") { identity in
                let server = try await RelaySignallingServer()

                let outcome = await returnsWithin(3, server) { () -> RelaySignallingError? in
                    do {
                        _ = try await RelaySignallingConnection.redeemReferral(
                            at: server.url, clientID: "phone-1", code: "ABCDEFGH", identity: identity, deadline: 0.3
                        )
                        return nil
                    } catch { return error as? RelaySignallingError }
                }

                #expect(outcome == .some(.timedOut))
            }
        }
    }
}
