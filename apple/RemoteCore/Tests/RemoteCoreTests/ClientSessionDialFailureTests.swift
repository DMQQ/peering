import Foundation
import Network
import Testing

@testable import RemoteCore

private struct RelayRefusal: Sendable, CustomStringConvertible {
    let error: RelaySignallingError
    let cause: ClientSession.FailureCause
    let card: ClientSession.FailureCause.Card?
    var description: String { "\(error)" }
}

private final class EventCounter: @unchecked Sendable {
    /// Guards `quotaEvents`.
    private let lock = NSLock()
    private var quotaEvents = 0

    func record(_ event: ClientSession.Event) {
        if case .relayQuotaExceeded = event { lock.withLock { quotaEvents += 1 } }
    }

    var quota: Int { lock.withLock { quotaEvents } }
}

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("Dialling a Mac that cannot be reached")
    struct ClientSessionDialFailure {
        private static let hostID = "dial-mac"
        private static let refusals: [RelayRefusal] = [
            RelayRefusal(error: .hostOffline("dial-mac"), cause: .relayHostOffline, card: .hostNotRegistered),
            RelayRefusal(error: .timedOut, cause: .relayTimedOut, card: nil),
            RelayRefusal(error: .unexpectedResponse, cause: .relayUnavailable, card: nil),
            RelayRefusal(error: .refused(code: "other", message: "No."), cause: .relayRefused(message: "No."), card: nil),
            RelayRefusal(
                error: .refused(code: RelaySignallingError.versionRefusalCode, message: "host speaks v2, client speaks v1"),
                cause: .relayVersionMismatch(host: 2, client: 1), card: .updateThisApp
            ),
            RelayRefusal(
                error: .refused(code: RelaySignallingError.versionRefusalCode, message: "host speaks v1, client speaks v2"),
                cause: .relayVersionMismatch(host: 1, client: 2), card: .updateTheMac
            ),
        ]

        private func withSession(
            pinned: Bool,
            _ body: (ScriptedMac, ClientSession, SessionLog, EventCounter) async throws -> Void
        ) async throws {
            let pins = TestPins()
            defer { pins.destroy() }
            try await withTestEnds { client, macIdentity in
                if pinned { #expect(pins.store.record(hostID: Self.hostID, publicKey: macIdentity.publicKeyBytes)) }
                let mac = try ScriptedMac(identity: macIdentity)
                await mac.start()
                defer { mac.stop() }
                let log = SessionLog()
                let counter = EventCounter()
                let session = ClientSession(
                    identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store,
                    onEvent: { log.record($0); counter.record($0) }
                )
                defer { session.disconnect() }
                try await body(mac, session, log, counter)
            }
        }

        private func relayRefusing(_ error: RelaySignallingError, to session: ClientSession) -> FakeRelayRoutes {
            let routes = FakeRelayRoutes()
            session.relayRoutes = routes.routes { throw error }
            return routes
        }

        @Test func aRelayDialWithNoPinOnFileFailsAsNoPairingAndNeverAsksTheRelay() async throws {
            try await withSession(pinned: false) { _, session, log, _ in
                let routes = relayRefusing(.timedOut, to: session)
                await session.connect(to: .relay(hostID: Self.hostID, name: "Mac", entitlement: RelayEntitlement()), timeout: 5)

                #expect(log.failure == ClientSession.Failure.noPinOnFile(hostID: Self.hostID).errorDescription)
                #expect(session.failureReason == .noPinOnFile)
                #expect(session.failureCause == .noPinOnFile(hostID: Self.hostID))
                #expect(routes.requests == 0)
            }
        }

        @Test func aTailnetDialWithNoPinOnFileFailsAsNoPairing() async throws {
            try await withSession(pinned: false) { mac, session, log, _ in
                await session.connect(to: .tailnet(hostID: Self.hostID, name: "Mac", host: "127.0.0.1", port: mac.port), timeout: 5)

                #expect(session.failureCause == .noPinOnFile(hostID: Self.hostID))
                #expect(log.failure == ClientSession.Failure.noPinOnFile(hostID: Self.hostID).errorDescription)
                #expect(await mac.nextConnection(within: 0.5) == nil, "the Mac was dialled without a pin to check it by")
            }
        }

        @Test func aTailnetAddressThatCannotBeResolvedFailsWithoutDialling() async throws {
            try await withSession(pinned: true) { mac, session, log, _ in
                await session.connect(to: .tailnet(hostID: Self.hostID, name: "Mac", host: "host.invalid", port: mac.port), timeout: 5)
                #expect(log.failure == "host.invalid is not an address this phone can reach.")
                #expect(!log.isReady)
            }
        }

        @Test func anAddressThatCannotBeResolvedFailsWithoutDialling() async throws {
            try await withSession(pinned: false) { mac, session, log, _ in
                await session.connect(to: .address(host: "host.invalid", port: mac.port), timeout: 5)
                #expect(log.failure == "host.invalid is not an address this phone can reach.")
                #expect(await mac.nextConnection(within: 0.5) == nil)
            }
        }

        @Test(arguments: refusals) private func aRelayThatRefusesTheSessionIsReportedWithItsCause(_ refusal: RelayRefusal) async throws {
            try await withSession(pinned: true) { _, session, log, counter in
                let routes = relayRefusing(refusal.error, to: session)
                await session.connect(to: .relay(hostID: Self.hostID, name: "Mac", entitlement: RelayEntitlement()), timeout: 5)

                #expect(routes.requests == 1)
                #expect(session.failureCause == refusal.cause)
                #expect(session.failureCause?.card == refusal.card)
                #expect(log.failure != nil)
                #expect(counter.quota == 0)
            }
        }

        @Test func aRelayRouteWhoseAddressCannotBeResolvedFailsTheDial() async throws {
            try await withSession(pinned: true) { _, session, log, _ in
                let routes = FakeRelayRoutes()
                session.relayRoutes = routes.routes {
                    RelaySession(
                        controlHost: "127.0.0.1", controlPort: 1, videoHost: "host.invalid", videoPort: 1,
                        controlToken: Data(repeating: 1, count: 16), videoToken: Data(repeating: 2, count: 16), remainingSeconds: nil
                    )
                }
                await session.connect(to: .relay(hostID: Self.hostID, name: "Mac", entitlement: RelayEntitlement()), timeout: 5)

                #expect(log.failure == "The relay's address could not be resolved.")
                #expect(routes.requests == 1)
                #expect(!log.isReady)
            }
        }

        @Test func aRelayAllowanceSpentIsAnnouncedAsSuchBeforeTheFailure() async throws {
            try await withSession(pinned: true) { _, session, log, counter in
                _ = relayRefusing(.refused(code: "quotaExceeded", message: "Out of relay time today."), to: session)
                await session.connect(to: .relay(hostID: Self.hostID, name: "Mac", entitlement: RelayEntitlement()), timeout: 5)

                #expect(counter.quota == 1)
                #expect(session.failureCause == .relayRefused(message: "Out of relay time today."))
                #expect(log.failure != nil)
            }
        }

        @Test func aMacThatAnswersAsAnotherMacThanTheOneDialledByIDIsRefused() async throws {
            try await withSession(pinned: false) { mac, session, log, _ in
                let relay = try FakeRelay(forwardingTo: mac.port)
                let routes = FakeRelayRoutes()
                session.relayRoutes = routes.routes { relay.session }
                let attempt = Task {
                    await session.connect(to: .relayPairing(hostID: Self.hostID, name: "Mac", entitlement: RelayEntitlement()), timeout: 10)
                }
                let link = try #require(await mac.nextConnection(), "the client never reached the Mac through the relay")
                try await greet(link, serverID: "another-mac", alreadyPaired: false)
                await attempt.value

                try #require(await log.wait { $0.failure != nil })
                #expect(session.failureCause == .hostIDMismatch(dialled: Self.hostID, answered: "another-mac"))
                #expect(session.failureCause?.card == .wrongMac)
                #expect(session.failureReason == .hostIDMismatch)
                #expect(await link.next(within: 0.5)?.kind != .pairCommit, "pairing began with the wrong Mac")
            }
        }
    }
}
