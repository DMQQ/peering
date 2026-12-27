import Foundation
import Security
import Testing

@testable import RemoteCore

private struct LockedKeychain: ClientPinBacking {
    func read(_ slot: PinSlot) -> PinRead { .unavailable(errSecInteractionNotAllowed) }
    func write(_ data: Data, to slot: PinSlot) -> Bool { false }
    func delete(_ slot: PinSlot) -> Bool { false }
}

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("What a Mac that has proved nothing can make the phone record")
    struct ClientUnprovenMac {
        private static let hostID = "claimed-mac"
        private static let addresses = ["192.168.1.20:51515"]

        private enum Pins {
            case none
            case macKey
            case otherKey
            case unreadable
        }

        /// Dials by address, so the key is checked against the pin at the hello and not in the TLS handshake, and takes the phone's hello.
        private func withRig(
            pins kind: Pins,
            _ body: (MacLink, ClientSession, SessionLog) async throws -> Void
        ) async throws {
            let pins = TestPins()
            defer { pins.destroy() }
            try await withTestEnds { client, macIdentity in
                var store = pins.store
                switch kind {
                case .none: break
                case .macKey: #expect(store.record(hostID: Self.hostID, publicKey: macIdentity.publicKeyBytes))
                case .otherKey: #expect(store.record(hostID: Self.hostID, publicKey: Data([0x04] + [UInt8](repeating: 0x33, count: 64))))
                case .unreadable: store = ClientPinStore(backing: LockedKeychain())
                }
                let mac = try ScriptedMac(identity: macIdentity)
                defer { mac.stop() }
                let log = SessionLog()
                let session = ClientSession(identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: store, onEvent: { log.record($0) })
                defer { session.disconnect() }
                await session.connect(to: .address(host: "127.0.0.1", port: mac.port), timeout: 10)
                let link = try #require(await mac.nextConnection(), "the client never connected")
                _ = try await link.expect(.connectionRole)
                _ = try await link.expect(.clientHello)
                try await body(link, session, log)
            }
        }

        private func announceAddresses(on link: MacLink) {
            link.send(.directCandidates, DirectCandidates(addresses: Self.addresses))
        }

        private func position(in log: SessionLog, of matches: (ClientSession.Event) -> Bool) -> Int? {
            log.all.firstIndex(where: matches)
        }

        @Test func aMacWhoseKeyIsNotThePinnedOneIsNeverReportedAsTheHost() async throws {
            try await withRig(pins: .otherKey) { link, session, log in
                link.sendHello(serverID: Self.hostID, alreadyPaired: true)

                try #require(await log.wait { $0.failure != nil })
                #expect(session.failureReason == .pinMismatch)
                #expect(log.hosts.isEmpty, "a Mac that failed the pin was handed to the app as the paired one")
                #expect(session.serverHello == nil)
            }
        }

        @Test func anUnpinnedMacThatClaimsToBePairedIsNeverReportedAsTheHost() async throws {
            try await withRig(pins: .none) { link, session, log in
                link.sendHello(serverID: Self.hostID, alreadyPaired: true)

                try #require(await log.wait { $0.failure != nil })
                #expect(session.failureReason == .noPinOnFile)
                #expect(log.hosts.isEmpty, "a Mac with nothing but its own claim was handed to the app as the paired one")
                #expect(session.serverHello == nil)
            }
        }

        @Test func aMacAnsweringWhileThePinsCannotBeReadIsNeverReportedAsTheHost() async throws {
            try await withRig(pins: .unreadable) { link, session, log in
                link.sendHello(serverID: Self.hostID, alreadyPaired: true)

                try #require(await log.wait { $0.failure != nil })
                #expect(session.failureReason == .pinsUnreadable)
                #expect(log.hosts.isEmpty, "a Mac nothing could be checked against was handed to the app as the paired one")
                #expect(session.serverHello == nil)
            }
        }

        @Test func aMacWhoseKeyMatchesThePinIsReportedAsTheHostBeforeTheSessionIsReady() async throws {
            try await withRig(pins: .macKey) { link, session, log in
                link.sendHello(serverID: Self.hostID, alreadyPaired: true)

                try #require(await log.wait { $0.isReady }, "the session did not reach ready: \(log.phases)")
                #expect(log.hosts.map(\.serverID) == [Self.hostID])
                #expect(session.serverHello?.serverID == Self.hostID)
                let reported = try #require(position(in: log) { if case .host = $0 { true } else { false } })
                let ready = try #require(position(in: log) { if case .phase(.ready) = $0 { true } else { false } })
                #expect(reported < ready)
            }
        }

        @Test func aMacBeingPairedIsReportedAsTheHostOnceThePairingBegins() async throws {
            try await withRig(pins: .none) { link, session, log in
                link.sendHello(serverID: Self.hostID, alreadyPaired: false)

                _ = try await link.expect(.pairCommit)
                #expect(log.hosts.map(\.serverID) == [Self.hostID])
                #expect(session.serverHello?.serverID == Self.hostID)
            }
        }

        @Test func addressesFromAMacThatFailsThePinAreNeverReported() async throws {
            try await withRig(pins: .otherKey) { link, session, log in
                announceAddresses(on: link)
                link.sendHello(serverID: Self.hostID, alreadyPaired: true)

                try #require(await log.wait { $0.failure != nil })
                #expect(session.failureReason == .pinMismatch)
                #expect(log.hostAddresses.isEmpty, "addresses from a Mac that failed the pin were handed to the app to remember")
            }
        }

        @Test func addressesSentAheadOfTheHelloAreReportedOnlyOnceTheMacIsProven() async throws {
            try await withRig(pins: .macKey) { link, _, log in
                announceAddresses(on: link)
                link.sendHello(serverID: Self.hostID, alreadyPaired: true)

                try #require(await log.wait { $0.isReady && !$0.hostAddresses.isEmpty }, "the addresses were lost: \(log.phases)")
                #expect(log.hostAddresses == [Self.addresses])
                let ready = try #require(position(in: log) { if case .phase(.ready) = $0 { true } else { false } })
                let announced = try #require(position(in: log) { if case .hostAddresses = $0 { true } else { false } })
                #expect(ready < announced, "the addresses were reported before the pin was checked")
            }
        }

        @Test func addressesSentAheadOfAPairingAreNotReportedWhileTheCodeIsStillToBeCompared() async throws {
            try await withRig(pins: .none) { link, _, log in
                announceAddresses(on: link)
                link.sendHello(serverID: Self.hostID, alreadyPaired: false)

                _ = try await link.expect(.pairCommit)
                #expect(log.hostAddresses.isEmpty, "addresses from a Mac nobody has compared codes with were handed to the app to remember")
            }
        }
    }
}
