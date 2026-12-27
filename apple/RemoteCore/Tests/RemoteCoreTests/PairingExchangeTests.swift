import CryptoKit
import Foundation
import Testing

@testable import RemoteCore

@Suite("This phone's half of a first pairing")
struct PairingExchangeTests {
    private static let nonce = Data(repeating: 0x11, count: 32)

    /// A Mac's contribution and the commitment that binds it.
    private static func mac() -> (commitment: Data, reveal: PairingReveal) {
        let key = P256.KeyAgreement.PrivateKey().publicKey.x963Representation
        let nonce = Data(repeating: 0x5A, count: 32)
        return (PairingSAS.commitment(ephemeralPublicKey: key, nonce: nonce), PairingReveal(ephemeralPublicKey: key, nonce: nonce))
    }

    @Test func whatThePhoneRevealsIsWhatItCommittedTo() {
        let exchange = PairingExchange(nonce: Self.nonce)
        let reveal = exchange.reveal
        #expect(reveal.nonce == Self.nonce)
        #expect(PairingSAS.verify(commitment: exchange.commitment.commitment, ephemeralPublicKey: reveal.ephemeralPublicKey, nonce: reveal.nonce))
    }

    @Test func twoExchangesNeverShareAKey() {
        #expect(PairingExchange(nonce: Self.nonce).reveal.ephemeralPublicKey != PairingExchange(nonce: Self.nonce).reveal.ephemeralPublicKey)
    }

    @Test func aRevealCannotBeJudgedBeforeTheMacCommitted() {
        let exchange = PairingExchange(nonce: Self.nonce)
        #expect(exchange.macKeptItsCommitment(in: Self.mac().reveal) == nil)
    }

    @Test func aMacThatRevealsWhatItCommittedToIsAccepted() {
        var exchange = PairingExchange(nonce: Self.nonce)
        let mac = Self.mac()
        exchange.macCommitted(to: mac.commitment)
        #expect(exchange.macKeptItsCommitment(in: mac.reveal) == true)
    }

    @Test func aMacThatChangesItsContributionAfterCommittingIsCaught() {
        var exchange = PairingExchange(nonce: Self.nonce)
        exchange.macCommitted(to: Self.mac().commitment)
        #expect(exchange.macKeptItsCommitment(in: Self.mac().reveal) == false)
    }

    @Test func theTranscriptBindsBothContributionsAndTheKeyTheConnectionPresented() {
        let ephemeral = P256.KeyAgreement.PrivateKey()
        let exchange = PairingExchange(ephemeral: ephemeral, nonce: Self.nonce)
        let mac = Self.mac()
        let identityKey = Data(repeating: 0x07, count: 65)

        let transcript = exchange.transcript(clientID: "phone-1", serverID: "mac-1", macReveal: mac.reveal, serverIdentityKey: identityKey)

        #expect(transcript == PairingTranscript(
            protocolVersion: ProtocolInfo.version,
            clientID: "phone-1",
            serverID: "mac-1",
            clientEphemeralPublicKey: ephemeral.publicKey.x963Representation,
            serverEphemeralPublicKey: mac.reveal.ephemeralPublicKey,
            clientNonce: Self.nonce,
            serverNonce: mac.reveal.nonce,
            serverIdentityPublicKey: identityKey
        ))
    }

    @Test func aScannedSecretProvesNothingUntilTheTranscriptIsAgreed() {
        var exchange = PairingExchange(nonce: Self.nonce)
        let secret = Data(repeating: 0x42, count: 32)
        #expect(exchange.proof(secret: secret) == nil)

        let transcript = exchange.transcript(clientID: "phone-1", serverID: "mac-1", macReveal: Self.mac().reveal, serverIdentityKey: Data(repeating: 0x07, count: 65))
        exchange.agreed(on: transcript)

        let proof = exchange.proof(secret: secret)
        #expect(proof == PairingSAS.proof(secret: secret, transcript: transcript))
        #expect(proof != exchange.proof(secret: Data(repeating: 0x43, count: 32)), "the proof did not depend on the secret")
    }
}
