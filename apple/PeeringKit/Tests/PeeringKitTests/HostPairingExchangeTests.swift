import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("The Mac's half of a pairing shows its contribution only after the phone committed, and checks what the phone reveals")
struct HostPairingExchangeTests {
    private let macKey = Data(repeating: 0xA1, count: 65)
    private let macNonce = Data(repeating: 0xA2, count: 32)
    private let phoneKey = Data(repeating: 0xB1, count: 65)
    private let phoneNonce = Data(repeating: 0xB2, count: 32)
    private let identityKey = Data(repeating: 0xC1, count: 65)

    private var exchange: HostPairingExchange {
        HostPairingExchange(ephemeralPublicKey: macKey, nonce: macNonce)
    }

    private var phoneReveal: PairingReveal {
        PairingReveal(ephemeralPublicKey: phoneKey, nonce: phoneNonce)
    }

    private var phoneCommitment: Data {
        PairingSAS.commitment(ephemeralPublicKey: phoneKey, nonce: phoneNonce)
    }

    private func agreed(_ exchange: inout HostPairingExchange) -> PairingTranscript? {
        _ = exchange.phoneCommitted(to: phoneCommitment)
        return exchange.phoneRevealed(phoneReveal, clientID: "phone", serverID: "mac", serverIdentityKey: identityKey)
    }

    @Test func whatTheMacRevealsIsWhatItCommittedTo() {
        var exchange = exchange
        let commitment = exchange.commitment.commitment

        let reveal = exchange.phoneCommitted(to: phoneCommitment)

        #expect(PairingSAS.verify(commitment: commitment, ephemeralPublicKey: reveal.ephemeralPublicKey, nonce: reveal.nonce))
        #expect(reveal == PairingReveal(ephemeralPublicKey: macKey, nonce: macNonce))
    }

    /// The phone builds the same transcript from its side, which is why both screens show the same digits.
    @Test func theTranscriptCoversBothContributionsAndTheMacsIdentity() {
        var exchange = exchange

        let transcript = agreed(&exchange)

        #expect(transcript == PairingTranscript(
            protocolVersion: ProtocolInfo.version,
            clientID: "phone",
            serverID: "mac",
            clientEphemeralPublicKey: phoneKey,
            serverEphemeralPublicKey: macKey,
            clientNonce: phoneNonce,
            serverNonce: macNonce,
            serverIdentityPublicKey: identityKey
        ))
    }

    /// A phone that could change its contribution after seeing the Mac's could grind for matching digits.
    @Test func aPhoneThatRevealsSomethingElseThanItCommittedToIsRefused() {
        var exchange = exchange
        _ = exchange.phoneCommitted(to: phoneCommitment)

        let other = PairingReveal(ephemeralPublicKey: phoneKey, nonce: Data(repeating: 0xFF, count: 32))

        #expect(exchange.phoneRevealed(other, clientID: "phone", serverID: "mac", serverIdentityKey: identityKey) == nil)
    }

    @Test func aRevealWithNoCommitmentBeforeItIsRefused() {
        var exchange = exchange

        #expect(exchange.phoneRevealed(phoneReveal, clientID: "phone", serverID: "mac", serverIdentityKey: identityKey) == nil)
    }

    @Test func aProofMadeWithTheScannedSecretIsAccepted() throws {
        var exchange = exchange
        let revealed = agreed(&exchange)
        let transcript = try #require(revealed)
        let secret = Data(repeating: 0x5E, count: 16)
        exchange.showedCode(carrying: secret)

        #expect(exchange.accepts(proof: PairingSAS.proof(secret: secret, transcript: transcript)))
    }

    /// The digits can be computed by anyone on the connection; only the code on the Mac's screen carries the secret.
    @Test func aProofMadeWithoutTheSecretIsRefused() throws {
        var exchange = exchange
        let revealed = agreed(&exchange)
        let transcript = try #require(revealed)
        exchange.showedCode(carrying: Data(repeating: 0x5E, count: 16))

        #expect(!exchange.accepts(proof: PairingSAS.proof(secret: Data(repeating: 0x00, count: 16), transcript: transcript)))
    }

    @Test func noProofIsAcceptedBeforeTheDigitsExist() {
        let exchange = exchange

        #expect(!exchange.accepts(proof: Data(repeating: 0, count: 32)))
    }

    /// By then the Mac's contribution is known, so a commitment made after it could be to values chosen to match the digits.
    @Test func aSecondCommitmentAfterTheMacRevealedIsRefused() {
        var exchange = exchange
        _ = exchange.phoneCommitted(to: phoneCommitment)
        let chosen = PairingReveal(ephemeralPublicKey: phoneKey, nonce: Data(repeating: 0xEE, count: 32))
        _ = exchange.phoneCommitted(to: PairingSAS.commitment(ephemeralPublicKey: chosen.ephemeralPublicKey, nonce: chosen.nonce))

        #expect(exchange.phoneRevealed(chosen, clientID: "phone", serverID: "mac", serverIdentityKey: identityKey) == nil)
    }
}
