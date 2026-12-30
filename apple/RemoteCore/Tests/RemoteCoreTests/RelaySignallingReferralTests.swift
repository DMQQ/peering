import CryptoKit
import Foundation
import Testing

@testable import RemoteCore

private let referralReply = RelaySignallingServer.json([
    "type": "referral", "code": "ABCDEFGH", "bonusSeconds": 3600, "bonusEndsAt": 1_760_000_000,
    "redeemed": true, "invitesEarned": 2, "invitesMax": 5,
])

private let expectedReferral = RelayReferral(
    code: "ABCDEFGH", bonusSeconds: 3600, bonusEndsAt: Date(timeIntervalSince1970: 1_760_000_000),
    redeemed: true, invitesEarned: 2, invitesMax: 5
)

private func verifies(key: String, signature: String, over message: Data) throws -> Bool {
    let keyBytes = try #require(Data(hexString: key))
    let signatureBytes = try #require(Data(hexString: signature))
    let publicKey = try P256.Signing.PublicKey(x963Representation: keyBytes)
    return try publicKey.isValidSignature(P256.Signing.ECDSASignature(derRepresentation: signatureBytes), for: message)
}

private extension Data {
    init?(hexString: String) {
        guard hexString.count.isMultiple(of: 2) else { return nil }
        var bytes = [UInt8]()
        var index = hexString.startIndex
        while index < hexString.endIndex {
            let next = hexString.index(index, offsetBy: 2)
            guard let byte = UInt8(hexString[index..<next], radix: 16) else { return nil }
            bytes.append(byte)
            index = next
        }
        self.init(bytes)
    }
}

extension ClientPairingTests {
    @Suite("Referral and device proofs against a scripted relay", .timeLimit(.minutes(1)))
    struct RelaySignallingReferralTests {
        @Test func statusIsAskedWithASignedProofAndAnswersTheReferral() async throws {
            try await withIdentity(role: .client, commonName: "Test iPhone") { identity in
                let server = try await RelaySignallingServer { _ in [referralReply] }
                defer { server.stop() }

                let referral = try await RelaySignallingConnection.referralStatus(
                    at: server.url, clientID: "phone-1", identity: identity
                )

                #expect(referral == expectedReferral)
                let sent = try #require(server.received.first)
                #expect(sent.type == "referralStatus")
                #expect(sent.string("clientId") == "phone-1")
                let time = try #require(Self.proofTime(sent))
                #expect(sent.string("publicKey") == identity.publicKeyBytes.map { String(format: "%02x", $0) }.joined())
                #expect(try verifies(
                    key: try #require(sent.string("publicKey")), signature: try #require(sent.string("proof")),
                    over: RelayDeviceProof.referralStatusPayload(clientID: "phone-1", proofTime: time)
                ))
            }
        }

        @Test func redeemSignsTheCodeAsSentAndAnswersTheReferral() async throws {
            try await withIdentity(role: .client, commonName: "Test iPhone") { identity in
                let server = try await RelaySignallingServer { _ in [referralReply] }
                defer { server.stop() }

                let referral = try await RelaySignallingConnection.redeemReferral(
                    at: server.url, clientID: "phone-1", code: "ZYXWVUTS", identity: identity
                )

                #expect(referral == expectedReferral)
                let sent = try #require(server.received.first)
                #expect(sent.type == "redeemReferral")
                #expect(sent.string("code") == "ZYXWVUTS")
                let time = try #require(Self.proofTime(sent))
                let key = try #require(sent.string("publicKey"))
                let signature = try #require(sent.string("proof"))
                #expect(try verifies(key: key, signature: signature,
                    over: RelayDeviceProof.redeemReferralPayload(clientID: "phone-1", code: "ZYXWVUTS", proofTime: time)))
                #expect(try !verifies(key: key, signature: signature,
                    over: RelayDeviceProof.redeemReferralPayload(clientID: "phone-1", code: "OTHERONE", proofTime: time)))
            }
        }

        @Test(arguments: ["proofRequired", "proofInvalid", "referralOwnCode", "referralAlreadyRedeemed", "tooManyRequests"])
        func everyRefusalComesBackWithItsCode(code: String) async throws {
            try await withIdentity(role: .client, commonName: "Test iPhone") { identity in
                let server = try await RelaySignallingServer { _ in [RelaySignallingServer.error(code, "why")] }
                defer { server.stop() }

                await #expect(throws: RelaySignallingError.refused(code: RelayErrorCode(rawValue: code), message: "why")) {
                    try await RelaySignallingConnection.redeemReferral(
                        at: server.url, clientID: "phone-1", code: "ABCDEFGH", identity: identity
                    )
                }
                await #expect(throws: RelaySignallingError.refused(code: RelayErrorCode(rawValue: code), message: "why")) {
                    try await RelaySignallingConnection.referralStatus(at: server.url, clientID: "phone-1", identity: identity)
                }
            }
        }

        @Test func unrelatedMessagesAreSkippedBeforeTheReferral() async throws {
            try await withIdentity(role: .client, commonName: "Test iPhone") { identity in
                let server = try await RelaySignallingServer { _ in
                    [RelaySignallingServer.json(["type": "pong"]), referralReply]
                }
                defer { server.stop() }

                let referral = try await RelaySignallingConnection.referralStatus(
                    at: server.url, clientID: "phone-1", identity: identity
                )

                #expect(referral == expectedReferral)
            }
        }

        @Test func aReferralWithoutAnEndTimeHasNoBonusEnd() async throws {
            try await withIdentity(role: .client, commonName: "Test iPhone") { identity in
                let server = try await RelaySignallingServer { _ in
                    [RelaySignallingServer.json([
                        "type": "referral", "code": "ABCDEFGH", "bonusSeconds": 0,
                        "redeemed": false, "invitesEarned": 0, "invitesMax": 5,
                    ])]
                }
                defer { server.stop() }

                let referral = try await RelaySignallingConnection.referralStatus(
                    at: server.url, clientID: "phone-1", identity: identity
                )

                #expect(referral.bonusEndsAt == nil)
                #expect(!referral.redeemed)
            }
        }

        @Test func cancellingARedeemClosesTheSocket() async throws {
            try await withIdentity(role: .client, commonName: "Test iPhone") { identity in
                let server = try await RelaySignallingServer()
                defer { server.stop() }

                let attempt = Task {
                    try await RelaySignallingConnection.redeemReferral(at: server.url, clientID: "phone-1", code: "ABCDEFGH", identity: identity)
                }
                #expect(await waitUntil(within: 5) { server.received.count == 1 })
                attempt.cancel()

                await #expect(throws: Error.self) { try await attempt.value }
                #expect(await waitUntil(within: 5) { server.connectionsClosed == 1 })
            }
        }

        @Test func aRelayThatClosesDuringReferralFailsTheCall() async throws {
            try await withIdentity(role: .client, commonName: "Test iPhone") { identity in
                let server = try await RelaySignallingServer { _ in [.close] }
                defer { server.stop() }

                await #expect(throws: Error.self) {
                    try await RelaySignallingConnection.referralStatus(at: server.url, clientID: "phone-1", identity: identity)
                }
            }
        }

        @Test func everyProofKindIsSignedOverItsOwnPayloadAndNoOther() async throws {
            try await withIdentity(role: .client, commonName: "Test iPhone") { identity in
                let now = Date(timeIntervalSince1970: 1_760_000_123)
                let host = try RelayDeviceProof.make(deviceID: "mac-1", identity: identity, now: now)
                let client = try RelayDeviceProof.makeClientProof(clientID: "phone-1", identity: identity, now: now)
                let status = try RelayDeviceProof.makeReferralStatusProof(clientID: "phone-1", identity: identity, now: now)
                let redeem = try RelayDeviceProof.makeRedeemReferralProof(
                    clientID: "phone-1", code: "ABCDEFGH", identity: identity, now: now
                )
                let payloads: [(RelayDeviceProof, Data)] = [
                    (host, RelayDeviceProof.payload(deviceID: "mac-1", proofTime: 1_760_000_123)),
                    (client, RelayDeviceProof.clientPayload(clientID: "phone-1", proofTime: 1_760_000_123)),
                    (status, RelayDeviceProof.referralStatusPayload(clientID: "phone-1", proofTime: 1_760_000_123)),
                    (redeem, RelayDeviceProof.redeemReferralPayload(clientID: "phone-1", code: "ABCDEFGH", proofTime: 1_760_000_123)),
                ]

                for (index, (proof, _)) in payloads.enumerated() {
                    #expect(proof.proofTime == 1_760_000_123)
                    #expect(proof.publicKey.count == 130 && proof.publicKey.hasPrefix("04"))
                    for (other, (_, payload)) in payloads.enumerated() {
                        let valid = try verifies(key: proof.publicKey, signature: proof.signature, over: payload)
                        #expect(valid == (index == other))
                    }
                }
            }
        }

        @Test func aClockBeforeTheEpochStampsZero() async throws {
            try await withIdentity(role: .client, commonName: "Test iPhone") { identity in
                let proof = try RelayDeviceProof.make(deviceID: "m", identity: identity, now: Date(timeIntervalSince1970: -50))
                #expect(proof.proofTime == 0)
            }
        }

        private static func proofTime(_ message: RelaySignallingServer.Received) -> UInt64? {
            if case .number(let value) = message.object["proofTime"] { return UInt64(value) }
            return nil
        }
    }
}
