import CryptoKit
import Foundation
import Security
import Testing

@testable import RemoteCore

private final class SwitchableKeychain: ClientPinBacking, @unchecked Sendable {
    /// Guards `items`, `lockedStatus` and `failingWrites`.
    private let lock = NSLock()
    private var items: [String: Data] = [:]
    private var lockedStatus: OSStatus?
    private var failingWrites = false

    func read(_ slot: PinSlot) -> PinRead {
        lock.withLock {
            if let lockedStatus { return .unavailable(lockedStatus) }
            return items["\(slot)"].map(PinRead.found) ?? .notFound
        }
    }

    func write(_ data: Data, to slot: PinSlot) -> Bool {
        lock.withLock {
            if lockedStatus != nil || failingWrites { return false }
            items["\(slot)"] = data
            return true
        }
    }

    func delete(_ slot: PinSlot) -> Bool {
        lock.withLock { items["\(slot)"] = nil; return lockedStatus == nil }
    }

    func lockKeychain() { lock.withLock { lockedStatus = errSecInteractionNotAllowed } }
    func failWrites() { lock.withLock { failingWrites = true } }
}

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("A pairing that goes wrong")
    struct ClientSessionPairingFailure {
        private static let hostID = "pairing-mac"

        private func withRig(
            keychain: SwitchableKeychain = SwitchableKeychain(),
            _ body: (ScriptedMac, ClientSession, SessionLog, SelfSignedIdentity, SwitchableKeychain) async throws -> Void
        ) async throws {
            try await withTestEnds { client, macIdentity in
                let mac = try ScriptedMac(identity: macIdentity)
                await mac.start()
                defer { mac.stop() }
                let log = SessionLog()
                let session = ClientSession(
                    identity: client, clientID: "phone-1", clientName: "Test iPhone",
                    pins: ClientPinStore(backing: keychain), onEvent: { log.record($0) }
                )
                defer { session.disconnect() }
                try await body(mac, session, log, macIdentity, keychain)
            }
        }

        /// Dials, answers the hello as an unpaired Mac and takes the phone's commitment.
        private func reachCommitment(_ mac: ScriptedMac, _ session: ClientSession) async throws -> MacLink {
            await session.connect(to: .address(host: "127.0.0.1", port: mac.port), timeout: 10)
            let link = try #require(await mac.nextConnection(), "the client never connected")
            try await greet(link, serverID: Self.hostID, alreadyPaired: false)
            _ = try await link.expect(.pairCommit)
            return link
        }

        /// Plays the Mac's half up to the comparison of digits and answers it as the person would.
        private func reachConfirmed(_ mac: ScriptedMac, _ session: ClientSession, _ log: SessionLog) async throws -> MacLink {
            let link = try await reachCommitment(mac, session)
            let ephemeral = P256.KeyAgreement.PrivateKey()
            let nonce = Data(repeating: 0x5A, count: 32)
            link.send(.pairCommit, PairingCommit(commitment: PairingSAS.commitment(
                ephemeralPublicKey: ephemeral.publicKey.x963Representation, nonce: nonce
            )))
            _ = try await link.expect(.pairReveal)
            link.send(.pairReveal, PairingReveal(ephemeralPublicKey: ephemeral.publicKey.x963Representation, nonce: nonce))
            try #require(await log.wait { $0.confirmingCode != nil }, "the comparison of digits was never reached")
            session.confirmPairing(accepted: true)
            _ = try await link.expect(.pairConfirm)
            return link
        }

        private func expectFailure(
            _ session: ClientSession, _ log: SessionLog, message: String, reason: ClientSession.FailureReason, cause: ClientSession.FailureCause?
        ) async throws {
            try #require(await log.wait { $0.failure != nil }, "the session never failed: \(log.phases)")
            #expect(log.failure == message)
            #expect(session.failureReason == reason)
            #expect(session.failureCause == cause)
            #expect(!log.isReady)
        }

        @Test func aCommitmentThatCannotBeDecodedEndsThePairing() async throws {
            try await withRig { mac, session, log, _, _ in
                let link = try await reachCommitment(mac, session)
                link.send(Frame(kind: .pairCommit, payload: Data("junk".utf8)))
                try await expectFailure(session, log, message: "The Mac's pairing commitment could not be read.", reason: .handshake, cause: .handshakeUnreadable)
            }
        }

        @Test func aFrameOtherThanTheCommitmentEndsThePairing() async throws {
            try await withRig { mac, session, log, _, _ in
                let link = try await reachCommitment(mac, session)
                link.send(Frame(kind: .pong))
                try await expectFailure(
                    session, log,
                    message: ClientSession.Failure.unexpected(.pong, expected: "pairCommit").errorDescription ?? "",
                    reason: .handshake, cause: .handshakeUnreadable
                )
            }
        }

        @Test func aRefusalInPlaceOfTheCommitmentShowsTheMacsReason() async throws {
            try await withRig { mac, session, log, _, _ in
                let link = try await reachCommitment(mac, session)
                link.send(.pairResult, PairResult(accepted: false, reason: "Another device is pairing with this Mac right now. Try again in a minute."))
                try await expectFailure(
                    session, log,
                    message: "Another device is pairing with this Mac right now. Try again in a minute.",
                    reason: .pairingRefused, cause: nil
                )
            }
        }

        @Test func aRevealThatCannotBeDecodedEndsThePairing() async throws {
            try await withRig { mac, session, log, _, _ in
                let link = try await reachCommitment(mac, session)
                link.send(.pairCommit, PairingCommit(commitment: Data(repeating: 1, count: 32)))
                _ = try await link.expect(.pairReveal)
                link.send(Frame(kind: .pairReveal, payload: Data("junk".utf8)))
                try await expectFailure(session, log, message: "The Mac's pairing reveal could not be read.", reason: .handshake, cause: .handshakeUnreadable)
            }
        }

        @Test func aFrameOtherThanTheRevealEndsThePairing() async throws {
            try await withRig { mac, session, log, _, _ in
                let link = try await reachCommitment(mac, session)
                link.send(.pairCommit, PairingCommit(commitment: Data(repeating: 1, count: 32)))
                _ = try await link.expect(.pairReveal)
                link.send(Frame(kind: .pong))
                try await expectFailure(
                    session, log,
                    message: ClientSession.Failure.unexpected(.pong, expected: "pairReveal").errorDescription ?? "",
                    reason: .handshake, cause: .handshakeUnreadable
                )
            }
        }

        @Test func aRevealThatIsNotWhatWasCommittedToIsRefused() async throws {
            try await withRig { mac, session, log, _, _ in
                let link = try await reachCommitment(mac, session)
                let ephemeral = P256.KeyAgreement.PrivateKey()
                link.send(.pairCommit, PairingCommit(commitment: PairingSAS.commitment(
                    ephemeralPublicKey: ephemeral.publicKey.x963Representation, nonce: Data(repeating: 1, count: 32)
                )))
                _ = try await link.expect(.pairReveal)
                link.send(.pairReveal, PairingReveal(ephemeralPublicKey: ephemeral.publicKey.x963Representation, nonce: Data(repeating: 2, count: 32)))
                try await expectFailure(
                    session, log,
                    message: ClientSession.Failure.commitmentMismatch.errorDescription ?? "",
                    reason: .handshake, cause: .handshakeUnreadable
                )
            }
        }

        @Test func aFrameWhileThePersonComparesDigitsIsIgnored() async throws {
            try await withRig { mac, session, log, _, _ in
                let link = try await reachCommitment(mac, session)
                let ephemeral = P256.KeyAgreement.PrivateKey()
                let nonce = Data(repeating: 9, count: 32)
                link.send(.pairCommit, PairingCommit(commitment: PairingSAS.commitment(ephemeralPublicKey: ephemeral.publicKey.x963Representation, nonce: nonce)))
                _ = try await link.expect(.pairReveal)
                link.send(.pairReveal, PairingReveal(ephemeralPublicKey: ephemeral.publicKey.x963Representation, nonce: nonce))
                try #require(await log.wait { $0.confirmingCode != nil })

                link.send(Frame(kind: .pairResult, payload: Data("early".utf8)))
                try await Task.sleep(for: .milliseconds(300))
                #expect(log.failure == nil, "a frame that raced the person's decision failed the session")
                #expect(session.phase == .confirming(code: try #require(log.confirmingCode)))
            }
        }

        @Test func aPairingTheMacRefusesFailsWithItsReason() async throws {
            try await withRig { mac, session, log, _, keychain in
                let link = try await reachConfirmed(mac, session, log)
                link.send(.pairResult, PairResult(accepted: false, reason: "The code did not match."))
                try await expectFailure(session, log, message: "The code did not match.", reason: .pairingRefused, cause: nil)
                #expect(ClientPinStore(backing: keychain).pin(for: Self.hostID) == nil)
            }
        }

        @Test func aRefusalWithNoReasonGetsAnAnswerAnyway() async throws {
            try await withRig { mac, session, log, _, _ in
                let link = try await reachConfirmed(mac, session, log)
                link.send(.pairResult, PairResult(accepted: false))
                try await expectFailure(session, log, message: "The Mac refused the pairing.", reason: .pairingRefused, cause: nil)
            }
        }

        @Test func aResultThatCannotBeDecodedEndsThePairing() async throws {
            try await withRig { mac, session, log, _, _ in
                let link = try await reachConfirmed(mac, session, log)
                link.send(Frame(kind: .pairResult, payload: Data("junk".utf8)))
                try await expectFailure(session, log, message: "The Mac's pairing result could not be read.", reason: .handshake, cause: .handshakeUnreadable)
            }
        }

        @Test func aFrameOtherThanTheResultEndsThePairing() async throws {
            try await withRig { mac, session, log, _, _ in
                let link = try await reachConfirmed(mac, session, log)
                link.send(Frame(kind: .pong))
                try await expectFailure(
                    session, log,
                    message: ClientSession.Failure.unexpected(.pong, expected: "pairResult").errorDescription ?? "",
                    reason: .handshake, cause: .handshakeUnreadable
                )
            }
        }

        @Test func aPairingThatCannotBeSavedIsNotReportedAsDone() async throws {
            try await withRig { mac, session, log, _, keychain in
                let link = try await reachConfirmed(mac, session, log)
                keychain.failWrites()
                link.send(.pairResult, PairResult(accepted: true))
                try await expectFailure(
                    session, log,
                    message: "The pairing succeeded but this device could not save it. Check that the Keychain is available.",
                    reason: .pairingNotSaved, cause: .pairingNotSaved
                )
            }
        }

        @Test func aKeychainThatLocksDuringPairingFailsAsUnreadable() async throws {
            try await withRig { mac, session, log, _, keychain in
                let link = try await reachConfirmed(mac, session, log)
                keychain.lockKeychain()
                link.send(.pairResult, PairResult(accepted: true))
                try await expectFailure(
                    session, log,
                    message: ClientSession.Failure.pinsUnreadable.errorDescription ?? "",
                    reason: .pinsUnreadable, cause: .pinsUnreadable
                )
            }
        }

        @Test func aLockedKeychainFailsTheHelloBeforeAnythingIsPaired() async throws {
            let keychain = SwitchableKeychain()
            keychain.lockKeychain()
            try await withRig(keychain: keychain) { mac, session, log, _, _ in
                await session.connect(to: .address(host: "127.0.0.1", port: mac.port), timeout: 10)
                let link = try #require(await mac.nextConnection(), "the client never connected")
                try await greet(link, serverID: Self.hostID, alreadyPaired: false)
                try await expectFailure(
                    session, log,
                    message: ClientSession.Failure.pinsUnreadable.errorDescription ?? "",
                    reason: .pinsUnreadable, cause: .pinsUnreadable
                )
                #expect(await link.next(within: 0.5)?.kind != .pairCommit, "pairing began with pins that could not be read")
            }
        }

        @Test func aPairingTheUserDeclinesTellsTheMacAndEndsWithoutAFailure() async throws {
            try await withRig { mac, session, log, _, keychain in
                let link = try await reachCommitment(mac, session)
                let ephemeral = P256.KeyAgreement.PrivateKey()
                let nonce = Data(repeating: 7, count: 32)
                link.send(.pairCommit, PairingCommit(commitment: PairingSAS.commitment(ephemeralPublicKey: ephemeral.publicKey.x963Representation, nonce: nonce)))
                _ = try await link.expect(.pairReveal)
                link.send(.pairReveal, PairingReveal(ephemeralPublicKey: ephemeral.publicKey.x963Representation, nonce: nonce))
                try #require(await log.wait { $0.confirmingCode != nil })

                session.confirmPairing(accepted: false)
                let confirm = try MessageCodec.decode(PairConfirm.self, from: try await link.expect(.pairConfirm).payload)
                #expect(confirm.accepted == false)
                #expect(log.notes.contains("Pairing declined."))
                #expect(session.phase == .disconnected)
                #expect(log.failure == nil)
                #expect(ClientPinStore(backing: keychain).pin(for: Self.hostID) == nil)
            }
        }
    }
}
