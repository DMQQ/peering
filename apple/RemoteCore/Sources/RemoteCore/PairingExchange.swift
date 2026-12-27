#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
import Foundation

/// This phone's half of a first pairing: what it contributes, what the Mac committed to, and the transcript both ends read the digits from.
/// See ``PairingSAS`` for why the commitment exists: without it an active attacker grinds a keypair until its own contribution reproduces the digits the Mac is about to display.
struct PairingExchange {
    private let ephemeral: P256.KeyAgreement.PrivateKey
    private let nonce: Data
    private var macCommitment: Data?
    private var transcript: PairingTranscript?

    init(ephemeral: P256.KeyAgreement.PrivateKey = P256.KeyAgreement.PrivateKey(), nonce: Data) {
        self.ephemeral = ephemeral
        self.nonce = nonce
    }

    /// What this phone sends first, binding it to a contribution it has not shown yet.
    var commitment: PairingCommit {
        PairingCommit(commitment: PairingSAS.commitment(ephemeralPublicKey: ephemeral.publicKey.x963Representation, nonce: nonce))
    }

    /// This phone's contribution, to send only once the Mac's commitment is in hand: sent first, it would let the Mac pick its own with ours already known.
    var reveal: PairingReveal {
        PairingReveal(ephemeralPublicKey: ephemeral.publicKey.x963Representation, nonce: nonce)
    }

    mutating func macCommitted(to commitment: Data) {
        macCommitment = commitment
    }

    /// Whether the Mac revealed what it committed to, or nil when no commitment of its was ever taken.
    func macKeptItsCommitment(in reveal: PairingReveal) -> Bool? {
        macCommitment.map { PairingSAS.verify(commitment: $0, ephemeralPublicKey: reveal.ephemeralPublicKey, nonce: reveal.nonce) }
    }

    /// Everything both sides exchanged, in a fixed order. `serverIdentityKey` is the key of the certificate actually received, not an application-layer field, which a man in the middle would simply rewrite.
    func transcript(clientID: String, serverID: String, macReveal: PairingReveal, serverIdentityKey: Data) -> PairingTranscript {
        PairingTranscript(
            protocolVersion: ProtocolInfo.version,
            clientID: clientID,
            serverID: serverID,
            clientEphemeralPublicKey: ephemeral.publicKey.x963Representation,
            serverEphemeralPublicKey: macReveal.ephemeralPublicKey,
            clientNonce: nonce,
            serverNonce: macReveal.nonce,
            serverIdentityPublicKey: serverIdentityKey
        )
    }

    mutating func agreed(on transcript: PairingTranscript) {
        self.transcript = transcript
    }

    /// The proof a scanned code's secret lets this phone give; nil before the transcript exists.
    func proof(secret: Data) -> Data? {
        transcript.map { PairingSAS.proof(secret: secret, transcript: $0) }
    }
}
