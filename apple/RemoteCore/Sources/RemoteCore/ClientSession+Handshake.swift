import Foundation
import os

extension ClientSession {
    /// What the session has learnt of the Mac it reached. Kept past the session's end: the app reads it after a drop.
    struct ReachedMac {
        /// The key of the certificate the connection presented.
        private(set) var key: Data?
        fileprivate(set) var hello: ServerHello?
        private(set) var catalog: CaptureCatalog?

        mutating func presented(key: Data?) {
            self.key = key
        }

        mutating func listed(_ catalog: CaptureCatalog) {
            self.catalog = catalog
        }
    }

    func handle(_ frame: Frame) {
        if frame.kind == .directCandidates {
            handleDirectCandidates(frame)
            return
        }
        // Each handler ends in a step only its own state allows. A disconnect or failure that lands while a frame is being handled therefore wins: written unchecked, the next state put a torn-down session back to ready.
        switch lock.withLock({ lifecycle.state }) {
        case .awaitingServerHello: handleServerHello(frame)
        case .awaitingServerCommit: handleServerCommit(frame)
        case .awaitingServerReveal: handleServerReveal(frame)
        case .awaitingUserConfirmation:
            // Nothing is expected here: a frame now would mean the Mac raced ahead of a decision
            // the user has not made yet, so it is ignored rather than acted on.
            clientSessionLog.notice("ignoring \(String(describing: frame.kind), privacy: .public) while awaiting the user's pairing decision")
        case .awaitingPairResult: handlePairResult(frame)
        case .ready: handleReady(frame)
        case .idle, .dialling, .ended:
            break
        }
    }

    /// The Mac's hello out of `frame`, or nil with the session already failed for what arrived in its place.
    private func readServerHello(_ frame: Frame) -> ServerHello? {
        if frame.kind == .error,
           let refusal = try? MessageCodec.decode(ErrorPayload.self, from: frame.payload),
           refusal.code == ErrorPayload.anotherDeviceCode {
            fail(Failure.anotherDeviceConnected)
            return nil
        }
        guard frame.kind == .serverHello else {
            fail(Failure.unexpected(frame.kind, expected: "serverHello"))
            return nil
        }
        guard let hello = try? MessageCodec.decode(ServerHello.self, from: frame.payload) else {
            fail("The Mac's hello could not be read.", reason: .handshake, cause: .handshakeUnreadable)
            return nil
        }
        guard hello.protocolVersion == ProtocolInfo.version else {
            fail(Failure.protocolMismatch(client: ProtocolInfo.version, host: hello.protocolVersion))
            return nil
        }
        return hello
    }

    func handleServerHello(_ frame: Frame) {
        guard let hello = readServerHello(frame) else { return }
        guard let serverKey = lock.withLock({ mac.key }) else {
            fail(Failure.noServerKey)
            return
        }

        // Before the pin and before the pairing: is this the Mac that was dialled? Checked here
        // rather than at the relay, which routes by ID but answers for whatever holds it.
        if let dialled = lock.withLock({ dial.pairingHostID }), hello.serverID != dialled {
            fail(Failure.hostIDMismatch(dialled: dialled, answered: hello.serverID))
            return
        }

        // The pin is checked after the handshake because until `serverHello` there is no knowing which Mac this is. Nothing an impostor could use has been sent yet.
        let pinned: Bool
        switch pinCheck(of: hello, presenting: serverKey) {
        case .refused(let failure):
            fail(failure)
            return
        case .matched: pinned = true
        case .unpinned: pinned = false
        }

        // Kept and reported only past the check: the app remembers a hello's name and addresses under the ID it claims, so one that failed overwrote the paired Mac's record.
        let kept = lock.withLock { () -> Bool in
            guard lifecycle.state == .awaitingServerHello else { return false }
            mac.hello = hello
            return true
        }
        guard kept else { return }
        emit(.host(hello))
        if pinned { emit(.note("The Mac's key matches the pin stored for it.")) }

        if hello.alreadyPaired {
            becomeReady(by: .macIsPaired)
        } else {
            beginPairing()
        }
    }

    private enum PinCheck {
        case matched
        /// Nothing is pinned for this Mac and it does not claim otherwise: it is paired from the start.
        case unpinned
        case refused(Failure)
    }

    private func pinCheck(of hello: ServerHello, presenting serverKey: Data) -> PinCheck {
        if let stored = pins.pin(for: hello.serverID) {
            return SPKI.matches(stored, serverKey) ? .matched : .refused(.pinMismatch(hostID: hello.serverID))
        }
        if pins.isUnreadable { return .refused(.pinsUnreadable) }
        // An unpinned Mac's own claim proves nothing: an impostor can make it, and trusting it
        // would pin the impostor's key without any code comparison. The user pairs again.
        return hello.alreadyPaired ? .refused(.noPinOnFile(hostID: hello.serverID)) : .unpinned
    }

    /// Opens the commitment exchange. See ``PairingExchange``.
    func beginPairing() {
        guard let nonce = try? Self.randomBytes(32) else {
            fail("This device could not obtain secure random bytes.", reason: .handshake)
            return
        }
        let exchange = PairingExchange(nonce: nonce)
        let opened = take(.pairingOpened) { pairing = exchange }
        guard opened.wasTaken else { return }
        announce(opened)
        connection()?.send(.pairCommit, exchange.commitment)
    }

    func handleServerCommit(_ frame: Frame) {
        guard frame.kind == .pairCommit else {
            if failIfRefused(frame) { return }
            fail(Failure.unexpected(frame.kind, expected: "pairCommit"))
            return
        }
        guard let commit = try? MessageCodec.decode(PairingCommit.self, from: frame.payload),
              let exchange = lock.withLock({ pairing })
        else {
            fail("The Mac's pairing commitment could not be read.", reason: .handshake, cause: .handshakeUnreadable)
            return
        }

        let committed = take(.macCommitted) { pairing?.macCommitted(to: commit.commitment) }
        guard committed.wasTaken else { return }
        announce(committed)
        connection()?.send(.pairReveal, exchange.reveal)
    }

    func handleServerReveal(_ frame: Frame) {
        guard frame.kind == .pairReveal else {
            if failIfRefused(frame) { return }
            fail(Failure.unexpected(frame.kind, expected: "pairReveal"))
            return
        }
        guard let reveal = try? MessageCodec.decode(PairingReveal.self, from: frame.payload) else {
            fail("The Mac's pairing reveal could not be read.", reason: .handshake, cause: .handshakeUnreadable)
            return
        }

        let (exchange, hello, serverKey) = lock.withLock { (pairing, mac.hello, mac.key) }
        guard let exchange, let keptCommitment = exchange.macKeptItsCommitment(in: reveal), let hello, let serverKey else {
            fail("The pairing exchange lost its state.", reason: .handshake)
            return
        }
        guard keptCommitment else {
            fail(Failure.commitmentMismatch)
            return
        }

        let transcript = exchange.transcript(clientID: clientID, serverID: hello.serverID, macReveal: reveal, serverIdentityKey: serverKey)
        announce(take(.macRevealed(code: PairingSAS.code(for: transcript))) { pairing?.agreed(on: transcript) })
    }

    /// A Mac that turns a pairing away (another device is pairing, too many attempts) answers with the refusal in place of its commitment. Showing its reason beats "update the app", which is what an unexpected frame reads as.
    private func failIfRefused(_ frame: Frame) -> Bool {
        guard frame.kind == .pairResult,
              let result = try? MessageCodec.decode(PairResult.self, from: frame.payload),
              !result.accepted
        else { return false }
        fail(result.reason ?? "The Mac refused the pairing.", reason: .pairingRefused)
        return true
    }

    func handlePairResult(_ frame: Frame) {
        guard frame.kind == .pairResult else {
            fail(Failure.unexpected(frame.kind, expected: "pairResult"))
            return
        }
        guard let result = try? MessageCodec.decode(PairResult.self, from: frame.payload) else {
            fail("The Mac's pairing result could not be read.", reason: .handshake, cause: .handshakeUnreadable)
            return
        }
        guard result.accepted else {
            fail(result.reason ?? "The Mac refused the pairing.", reason: .pairingRefused)
            return
        }

        // Recorded only once the Mac has confirmed it stored its half: a pin the Mac never agreed
        // to would leave every later connection failing with a mismatch that looks like an attack.
        let (hello, serverKey) = lock.withLock { (mac.hello, mac.key) }
        if let hello, let serverKey, !pins.record(hostID: hello.serverID, publicKey: serverKey) {
            if pins.isUnreadable {
                fail(Failure.pinsUnreadable)
                return
            }
            fail("The pairing succeeded but this device could not save it. Check that the Keychain is available.", reason: .pairingNotSaved, cause: .pairingNotSaved)
            return
        }

        emit(.note("Paired and pinned."))
        becomeReady(by: .macAccepted)
    }
}
