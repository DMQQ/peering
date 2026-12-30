import Foundation
import RemoteCore

/// This Mac's half of a first pairing: what it contributes, what the phone committed to, and the transcript both ends read the digits from. One per attempt, never persisted.
/// See ``PairingSAS`` for why the commitment exists: revealing first would let the other side pick its contribution with ours already known.
public struct HostPairingExchange: Sendable, Equatable {
    private let ephemeralPublicKey: Data
    private let nonce: Data
    private var phoneCommitment: Data?
    private var transcript: PairingTranscript?
    private var secret = Data()

    public init(ephemeralPublicKey: Data, nonce: Data) {
        self.ephemeralPublicKey = ephemeralPublicKey
        self.nonce = nonce
    }

    /// What this Mac sends first, binding it to a contribution it has not shown yet.
    public var commitment: PairingCommit {
        PairingCommit(commitment: PairingSAS.commitment(ephemeralPublicKey: ephemeralPublicKey, nonce: nonce))
    }

    /// The phone has committed, so this Mac's contribution may be shown. Only the first one counts: a later one could be to values chosen after seeing ours.
    public mutating func phoneCommitted(to commitment: Data) -> PairingReveal {
        if phoneCommitment == nil { phoneCommitment = commitment }
        return PairingReveal(ephemeralPublicKey: ephemeralPublicKey, nonce: nonce)
    }

    /// Everything both sides exchanged, or nil when the phone revealed something other than what it committed to.
    /// `serverIdentityKey` is the key of the certificate this Mac presents, which the phone reads from the connection itself.
    public mutating func phoneRevealed(
        _ reveal: PairingReveal, clientID: String, serverID: String, serverIdentityKey: Data
    ) -> PairingTranscript? {
        guard let phoneCommitment,
              PairingSAS.verify(commitment: phoneCommitment, ephemeralPublicKey: reveal.ephemeralPublicKey, nonce: reveal.nonce)
        else { return nil }
        let agreed = PairingTranscript(
            protocolVersion: ProtocolInfo.version,
            clientID: clientID,
            serverID: serverID,
            clientEphemeralPublicKey: reveal.ephemeralPublicKey,
            serverEphemeralPublicKey: ephemeralPublicKey,
            clientNonce: reveal.nonce,
            serverNonce: nonce,
            serverIdentityPublicKey: serverIdentityKey
        )
        transcript = agreed
        return agreed
    }

    /// The secret the code on this Mac's screen carries, which only a phone that scanned it can prove it holds.
    public mutating func showedCode(carrying secret: Data) {
        self.secret = secret
    }

    /// False before the digits exist: there is nothing yet a proof could be of.
    public func accepts(proof: Data) -> Bool {
        guard let transcript else { return false }
        return PairingSAS.verifyProof(proof, secret: secret, transcript: transcript)
    }
}
