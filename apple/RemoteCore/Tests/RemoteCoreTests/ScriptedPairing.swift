import CryptoKit
import Foundation
import Testing

@testable import RemoteCore

extension MacLink {
    /// Plays the Mac's half of a pairing from its commitment to the phone's confirmation, answering the comparison of digits as the person would. The hello must already be answered as an unpaired Mac and the phone's commitment taken.
    func pairUntilConfirmed(_ session: ClientSession, _ log: SessionLog) async throws {
        let ephemeral = P256.KeyAgreement.PrivateKey()
        let nonce = Data(repeating: 0x5A, count: 32)
        send(.pairCommit, PairingCommit(commitment: PairingSAS.commitment(
            ephemeralPublicKey: ephemeral.publicKey.x963Representation, nonce: nonce
        )))
        _ = try await expect(.pairReveal)
        send(.pairReveal, PairingReveal(ephemeralPublicKey: ephemeral.publicKey.x963Representation, nonce: nonce))
        try #require(await log.wait { $0.confirmingCode != nil }, "the comparison of digits was never reached")
        session.confirmPairing(accepted: true)
        _ = try await expect(.pairConfirm)
    }
}
