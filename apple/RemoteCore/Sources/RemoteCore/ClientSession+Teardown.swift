import CryptoKit
import Crypto
import Foundation
import Network
import Security
import os

extension ClientSession {
    /// Why the session failed, written once with the step that failed it.
    struct FailureRecord {
        let reason: FailureReason
        let cause: FailureCause?
        let diagnosis: FailureDiagnosis
    }

    func controlClosed(_ failure: ClientConnection.Failure) {
        // A cancel is this session's own doing, and whatever ended the attempt reports it: reported here as well, a disconnect was announced twice.
        guard failure != .cancelled else { return }
        // The Mac's own explanation arrives as an `.error` frame immediately before the close, and `fail` keeps the first failure: reporting the close as well would replace a sentence the user can act on with "connection reset".
        fail(failure.errorDescription ?? "The connection ended.", reason: FailureReason(failure), cause: FailureCause(failure))
    }

    func fail(_ failure: Failure) {
        fail(failure.errorDescription ?? "", reason: failure.reason, cause: failure.cause)
    }

    func fail(_ message: String, reason: FailureReason, cause: FailureCause? = nil) {
        let ended = lock.withLock { () -> EndedAttempt? in
            // The first failure is the one that counts: a connection that fails is reported twice (the transport's close handler and the `catch` in `connect`), and the refusal keeps the property and event stream from holding two sentences.
            // One found after a disconnect is nobody's: reported, it put a failure over a session the person had ended.
            guard let ended = endAttemptLocked(by: .fail(message)) else { return nil }
            failure = FailureRecord(reason: reason, cause: cause, diagnosis: diagnosisLocked(reason: reason))
            return ended
        }
        guard let ended else { return }
        release(ended)
        clientSessionLog.error("session failed: \(message, privacy: .public)")
        announce(ended.outcome)
        ended.cancelConnection()
    }

    /// What every ending owes once `lock` is released, before it reports its own phase.
    private func release(_ ended: EndedAttempt) {
        // To the callback only: ``endAttemptLocked(by:)`` queued it for ``events`` ahead of the phase.
        if let handover = ended.handover { onEvent(.handover(handover)) }
        previewRequests.failAll(.disconnected)
        ended.cancelTasks()
    }
}

extension ClientSession {
    // MARK: - Teardown

    public func disconnect() {
        guard let ended = lock.withLock({ endAttemptLocked(by: .disconnect) }) else { return }
        release(ended)
        coalescer.flush()
        ended.cancelConnection()
        announce(ended.outcome)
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
        disconnect(afterSending: { self.sendTerminal(.registerPushToken(Data()), completion: $0) }, settle: settle, completion: completion)
    }

    /// For a person who pressed Forget: the Mac unpairs this phone too, which takes its push token along. A Mac that does not know the request is told only to forget the token.
    public func disconnectAfterUnpairing(settle: TimeInterval = 0, completion: (@Sendable (PushTokenForgetOutcome) -> Void)? = nil) {
        guard serverHello?.unpairsOnRequest == true else {
            return disconnectAfterForgettingPushToken(settle: settle, completion: completion)
        }
        disconnect(
            afterSending: { sent in
                guard let connection = self.connection() else { return sent(ClientConnection.Failure.cancelled) }
                connection.send(Frame(kind: .unpair), completion: sent)
            },
            settle: settle,
            completion: completion
        )
    }

    private func disconnect(
        afterSending farewell: (@escaping @Sendable ((any Error)?) -> Void) -> Void,
        settle: TimeInterval,
        completion: (@Sendable (PushTokenForgetOutcome) -> Void)?
    ) {
        guard isReady else {
            clientSessionLog.notice("the session was not ready to say goodbye; the Mac was not told to forget this phone")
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
            clientSessionLog.notice("asked the Mac to forget: \(String(describing: outcome), privacy: .public)")
            self.disconnect()
            completion?(outcome)
        }
        farewell { error in
            guard error == nil, let connection = self.connection() else { return close(.notTold(.notSent)) }
            DispatchQueue.global().asyncAfter(deadline: .now() + settle) {
                connection.send(Frame(kind: .goodbye), completion: { _ in close(.told) })
            }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + Self.forgetPushTokenWait) { close(.notTold(.timedOut)) }
    }
}
