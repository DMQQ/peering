import Foundation
import Testing
@testable import RemoteCore

struct PairingProofTests {
    private func transcript(serverNonce: UInt8 = 4) -> PairingTranscript {
        PairingTranscript(
            protocolVersion: ProtocolInfo.version,
            clientID: "phone",
            serverID: "mac",
            clientEphemeralPublicKey: Data([1]),
            serverEphemeralPublicKey: Data([2]),
            clientNonce: Data([3]),
            serverNonce: Data([serverNonce]),
            serverIdentityPublicKey: Data([5])
        )
    }

    @Test func aProofFromTheRightSecretVerifies() {
        let secret = Data(repeating: 7, count: 16)
        let proof = PairingSAS.proof(secret: secret, transcript: transcript())
        #expect(PairingSAS.verifyProof(proof, secret: secret, transcript: transcript()))
    }

    /// The value comes from python3, not from this code: `hmac.new(bytes(range(16)), b"MacCast-Pairing-proof-v1" + transcript, hashlib.sha256)`, where every transcript field has its length in front as four big-endian bytes and the first field is `MacCast-Pairing-SAS-v1`.
    @Test func aProofIsTheBytesShippedVersionsCompute() {
        let frozen = PairingTranscript(
            protocolVersion: 1,
            clientID: "iphone-15-pro-max",
            serverID: "mac-studio-01",
            clientEphemeralPublicKey: Data(repeating: 0xA1, count: 65),
            serverEphemeralPublicKey: Data(repeating: 0xB2, count: 65),
            clientNonce: Data(repeating: 0xC3, count: 32),
            serverNonce: Data(repeating: 0xD4, count: 32),
            serverIdentityPublicKey: Data(repeating: 0xE5, count: 65)
        )
        let proof = PairingSAS.proof(secret: Data(0..<16), transcript: frozen)
        #expect(proof.map { String(format: "%02x", $0) }.joined() == "0d8b59c204a489f845817ed175f7393f642d8868df9362ad6b3d6fa93ad47931")
    }

    @Test func aProofFromAnotherSecretOrTranscriptFails() {
        let secret = Data(repeating: 7, count: 16)
        let proof = PairingSAS.proof(secret: secret, transcript: transcript())
        #expect(!PairingSAS.verifyProof(proof, secret: Data(repeating: 8, count: 16), transcript: transcript()))
        #expect(!PairingSAS.verifyProof(proof, secret: secret, transcript: transcript(serverNonce: 9)))
    }

    @Test func theSecretSurvivesTheQRCode() {
        let secret = Data((0..<16).map { UInt8($0 * 17) })
        let payload = PairingPayload.encode(code: "123456", secret: secret)
        #expect(PairingPayload.code(from: payload) == "123456")
        #expect(PairingPayload.secret(from: payload) == secret)
        #expect(PairingPayload.secret(from: "123456") == nil)
    }
}
