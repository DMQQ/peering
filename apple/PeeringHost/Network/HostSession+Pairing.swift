import CryptoKit
import Foundation
import PeeringKit
import RemoteCore
import os

extension HostSession {
    /// Starts the commitment exchange, without which an attacker could grind a keypair to reproduce
    /// the digits on screen. See ``PairingSAS``.
    func beginPairing() throws {
        if let refusal = claimPairingPrompt?() {
            refusePairing(refusal)
            return
        }
        let nonce = try Self.randomBytes(32)
        let exchange = HostPairingExchange(
            ephemeralPublicKey: P256.KeyAgreement.PrivateKey().publicKey.x963Representation, nonce: nonce
        )
        pairing = exchange
        send(.pairCommit, exchange.commitment)
        state = .awaitingClientCommit
    }

    func handleClientCommit(_ frame: Frame) throws {
        guard frame.kind == .pairCommit else { throw SessionError.unexpectedMessage(frame.kind) }
        let commit = try decodeControl(PairingCommit.self, from: frame, as: .pairCommit)

        // Only now, with the phone committed to its own value, is ours revealed.
        guard let reveal = pairing?.phoneCommitted(to: commit.commitment) else {
            throw SessionError.unexpectedMessage(frame.kind)
        }
        send(.pairReveal, reveal)
        state = .awaitingClientReveal
    }

    func handleClientReveal(_ frame: Frame) throws {
        guard frame.kind == .pairReveal else { throw SessionError.unexpectedMessage(frame.kind) }
        let reveal = try decodeControl(PairingReveal.self, from: frame, as: .pairReveal)

        guard let transcript = pairing?.phoneRevealed(
            reveal, clientID: clientID, serverID: device.id, serverIdentityKey: identity.publicKeyBytes
        ) else {
            throw SessionError.commitmentMismatch
        }

        let secret = try Self.randomBytes(16)
        pairing?.showedCode(carrying: secret)
        emit(.pairingCode(
            sessionID: id,
            code: PairingSAS.code(for: transcript),
            secret: secret,
            clientName: clientName,
            isRemote: arrivedThroughRelay
        ))
        state = .awaitingConfirmation
    }

    func handlePairConfirm(_ frame: Frame) throws {
        guard frame.kind == .pairConfirm else { throw SessionError.unexpectedMessage(frame.kind) }
        let confirm = try decodeControl(PairConfirm.self, from: frame, as: .pairConfirm)

        guard confirm.accepted, let peerPublicKey else {
            HostTelemetry.pairingRefused(stage: .confirm)
            rejectPairing(reason: "The codes did not match.")
            return
        }

        if let proof = confirm.proof {
            guard pairing?.accepts(proof: proof) == true else {
                HostTelemetry.pairingRefused(stage: .proof)
                rejectPairing(reason: "The pairing code was not accepted.")
                return
            }
            finishPairing(peerPublicKey: peerPublicKey)
        } else {
            // Digits typed by hand prove nothing: they can be computed from the handshake by anyone.
            state = .awaitingApproval
            emit(.pairingNeedsApproval(sessionID: id, clientName: clientName))
        }
    }

    /// The Mac user's answer for a pairing that arrived without the QR secret.
    func resolveApproval(approved: Bool) {
        guard state == .awaitingApproval, let peerPublicKey, approved else {
            if state == .awaitingApproval { HostTelemetry.pairingRefused(stage: .approval); rejectPairing(reason: "The pairing was declined on the Mac.") }
            return
        }
        finishPairing(peerPublicKey: peerPublicKey)
    }

    /// Ends a pairing this Mac's user did not get to see: the prompt is taken, or too many have been asked for.
    private func refusePairing(_ refusal: PairingGate.Refusal) {
        let reason: String
        switch refusal {
        case .anotherPairingInProgress: reason = "Another device is pairing with this Mac right now. Try again in a minute."
        case .tooManyAttempts: reason = "Too many pairing attempts. Try again in a minute."
        }
        hostSessionLog.notice("refused a pairing attempt: \(String(describing: refusal), privacy: .public)")
        sendThenClose(.pairResult, PairResult(accepted: false, reason: reason))
        state = .failed
    }

    private func rejectPairing(reason: String) {
        sendThenClose(.pairResult, PairResult(accepted: false, reason: reason))
        _ = releasePairingPrompt?()
        emit(.pairingCompleted(sessionID: id, clientName: clientName, accepted: false))
        state = .failed
    }

    private func finishPairing(peerPublicKey: Data) {
        guard pins.record(peerID: clientID, publicKey: peerPublicKey) else {
            // Checked: a lost write would report pairing while the next connection fails.
            HostTelemetry.pairingRefused(stage: .save)
            rejectPairing(reason: "Could not save the pairing.")
            return
        }

        send(.pairResult, PairResult(accepted: true))
        _ = releasePairingPrompt?()
        emit(.pairingCompleted(sessionID: id, clientName: clientName, accepted: true))
        if let hello = helloAwaitingPairing { announce(hello, presentedKey: peerPublicKey) }
        helloAwaitingPairing = nil
        becomeReady()
    }

    /// Lifts the small frame cap that applies until the peer is known, then tells the server.
    func becomeReady() {
        connection.limitFrames(to: nil)
        state = .ready
        wasAuthorized = true
        onVideoCodecsDeclared?(capabilities.videoCodecs)
        onAuthorized?(connection)
    }
}
