import CryptoKit
import Crypto
import Foundation
import Network
import Security
import os

extension ClientSession {
    func controlClosed(_ failure: ClientConnection.Failure) {
        lock.lock()
        let wasFailed = state == .failed
        let deliberate = failure == .cancelled
        lock.unlock()

        if deliberate {
            guard !wasFailed else { return }
            emit(.phase(.disconnected))
            return
        }
        // The Mac's own explanation arrives as an `.error` frame immediately before the
        // close. Reporting the close as well would replace a sentence the user can act on
        // with "connection reset".
        guard !wasFailed else { return }
        fail(failure.errorDescription ?? "The connection ended.", reason: FailureReason(failure), cause: FailureCause(failure))
    }

    func fail(_ failure: Failure) {
        fail(failure.errorDescription ?? "", reason: failure.reason, cause: failure.cause)
    }

    func fail(_ message: String, reason: FailureReason, cause: FailureCause? = nil) {
        stopStreams()
        lock.lock()
        // The first failure is the one that counts: a connection that fails is reported twice (the transport's close handler and the `catch` in `connect`), and this guard keeps the property and event stream from holding two sentences.
        guard state != .failed else {
            lock.unlock()
            return
        }
        connectGeneration &+= 1
        state = .failed
        _phase = .failed(message)
        _failureReason = reason
        _failureCause = cause
        _failureDiagnosis = diagnosisLocked(reason: reason, detail: self.control?.errorDetail)
        let video = self.video
        let videoConnect = self.videoConnectTask
        let videoReconnect = self.videoReconnectTask
        let control = self.control
        let relayProxy = self.relayProxy
        let datagrams = self.videoDatagrams
        self.video = nil
        self.videoConnectTask = nil
        self.videoReconnectTask = nil
        self.control = nil
        self.relayProxy = nil
        self.videoDatagrams = nil
        self.relaySession = nil
        directPathTask?.cancel()
        directPathTask = nil
        quicDirectPath = nil
        announcedCandidates = nil
        reportedPath = .relay
        pingTask?.cancel()
        pingTask = nil
        let handover = settleHandoverLocked(.sessionEnded, now: Self.monotonicNow())
        let videoWatch = stopVideoWatchLocked()
        lock.unlock()
        if let handover { emit(.handover(handover)) }

        previewRequests.failAll(.disconnected)
        videoWatch?.cancel()
        videoConnect?.cancel()
        videoReconnect?.cancel()
        clientSessionLog.error("session failed: \(message, privacy: .public)")
        emit(.phase(.failed(message)))
        // The video socket carries no handshake of its own and is authorized only by this
        // control session, so it dies with it. The datagram lane is the same arrangement one
        // step further out: the relay only forwards it while the session it belongs to lives.
        video?.cancel()
        datagrams?.cancel()
        relayProxy?.cancel()
        control?.cancel()
    }
}

extension ClientSession {
    // MARK: - Teardown

    public func disconnect() {
        stopStreams()
        lock.lock()
        connectGeneration &+= 1
        let control = self.control
        let video = self.video
        let videoConnect = self.videoConnectTask
        let videoReconnect = self.videoReconnectTask
        let relayProxy = self.relayProxy
        let datagrams = self.videoDatagrams
        self.control = nil
        self.video = nil
        self.videoConnectTask = nil
        self.videoReconnectTask = nil
        self.relayProxy = nil
        self.videoDatagrams = nil
        self.relaySession = nil
        directPathTask?.cancel()
        directPathTask = nil
        quicDirectPath = nil
        announcedCandidates = nil
        reportedPath = .relay
        usesRelayedSingleStream = false
        pingTask?.cancel()
        pingTask = nil
        let videoWatch = stopVideoWatchLocked()
        state = .idle
        _phase = .disconnected
        ephemeral = nil
        nonce = nil
        remoteCommitment = nil
        lock.unlock()

        videoWatch?.cancel()
        videoConnect?.cancel()
        videoReconnect?.cancel()
        coalescer.flush()
        video?.cancel()
        datagrams?.cancel()
        control?.cancel()
        relayProxy?.cancel()
        emit(.phase(.disconnected))
    }
}

/// Whether the Mac was asked to forget this phone's push token.
public enum PushTokenForgetOutcome: Sendable, Equatable {
    case told
    case notTold(Reason)

    public enum Reason: Sendable, Equatable {
        case notReady
        case notSent
        case timedOut
        case couldNotConnect
    }
}

extension ClientSession {
    /// How long a pressed Disconnect waits for the network to take the forget request. A link carrying a picture can hold a ping for seconds, and the request is the only thing that stops the Mac pushing to this phone.
    static let forgetPushTokenWait: TimeInterval = 3

    /// For a person who pressed Disconnect: the Mac is told to forget this phone's push token first, so nothing it has to say reaches the phone until it connects again. Closed once the network has taken the request, or after a short wait if it never does.
    /// The closures hold the session on purpose: the caller drops its reference at once, and a session that deallocates first cancels its connection before the request has left.
    /// - Parameter settle: a pause between the request leaving and the goodbye. The terminal and interactive traffic travel on separate QUIC streams, and the Mac closes the session on the goodbye, so on a connection whose terminal stream is new the goodbye can overtake the request and the forget is lost.
    /// - Parameter completion: called once, when the session is closed, with whether the Mac was told.
    public func disconnectAfterForgettingPushToken(settle: TimeInterval = 0, completion: (@Sendable (PushTokenForgetOutcome) -> Void)? = nil) {
        guard isReady else {
            clientSessionLog.notice("Disconnect pressed on a session that was not ready; the Mac was not told to forget the push token")
            disconnect()
            completion?(.notTold(.notReady))
            return
        }
        let once = OSAllocatedUnfairLock(initialState: false)
        let close: @Sendable (PushTokenForgetOutcome) -> Void = { outcome in
            let first = once.withLock { done -> Bool in
                defer { done = true }
                return !done
            }
            guard first else { return }
            clientSessionLog.notice("asked the Mac to forget the push token: \(String(describing: outcome), privacy: .public)")
            self.disconnect()
            completion?(outcome)
        }
        sendTerminal(.registerPushToken(Data())) { error in
            guard error == nil, let connection = self.connection() else { return close(.notTold(.notSent)) }
            DispatchQueue.global().asyncAfter(deadline: .now() + settle) {
                connection.send(Frame(kind: .goodbye), completion: { _ in close(.told) })
            }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + Self.forgetPushTokenWait) { close(.notTold(.timedOut)) }
    }
}
