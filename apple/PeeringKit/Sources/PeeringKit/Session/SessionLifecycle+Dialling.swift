import Foundation
import RemoteCore

/// Dials, and what their wire's answer moves the session to.
extension SessionLifecycle {
    mutating func open(_ intent: DialIntent, at now: Moment) -> [Effect] {
        // A Mac already open is brought to the front by the app, not dialled again: two sessions would be two clients on the Mac.
        guard !isLive else { return [] }
        var effects = cancellingTimer()
        // Only a quiet dial can be in flight here: any other is an open Mac, refused above.
        if case .dialling = state { effects.append(.closeDial) }
        if state != .idle { effects.append(.clearCarriedState) }
        dropStreak.reset()
        effects.append(startDial(intent, at: now))
        return effects
    }

    mutating func restore(at now: Moment) -> [Effect] {
        guard state == .idle else { return [] }
        return [startDial(.restore, at: now)]
    }

    mutating func handOver(at now: Moment) -> [Effect] {
        switch state {
        case .ready: return [startDial(.handover, hasBeenReady: true, at: now)]
        case .dialling(_, let run): return [redial(.handover, continuing: run, at: now)]
        case .idle, .waiting, .gaveUp, .ended: return []
        }
    }

    mutating func startDial(
        _ intent: DialIntent, hasBeenReady: Bool = false, attempt: Int = 0, since: ContinuousClock.Instant? = nil,
        comebackSince: ContinuousClock.Instant? = nil, metAppReturn: Bool = false, at now: Moment
    ) -> Effect {
        dialNumber += 1
        let dial = Dial(intent: intent, number: dialNumber)
        // The run begins with the dial, not only with a rung: the app also dials with no ladder behind it, and such a dial that never answers is otherwise unbounded.
        let since = intent.isByPerson ? since : (since ?? now.instant)
        state = .dialling(.starting, Run(
            dial: dial, hasBeenReady: hasBeenReady, attempt: attempt, since: since, comebackSince: comebackSince,
            metAppReturn: metAppReturn || intent == .returnFromBackground
        ))
        return .dial(dial)
    }

    mutating func redial(_ intent: DialIntent, continuing run: Run, at now: Moment) -> Effect {
        startDial(
            intent, hasBeenReady: run.hasBeenReady, attempt: run.attempt, since: run.since, comebackSince: run.comebackSince,
            metAppReturn: run.metAppReturn, at: now
        )
    }

    mutating func wireReported(_ phase: ClientSession.Phase, dial number: Int, failure: Failure?, at now: Moment) -> [Effect] {
        guard let dial = currentDial, dial.number == number else { return [] }
        switch phase {
        case .idle: return []
        case .connecting: return progress(to: .reaching)
        case .handshaking: return progress(to: .securing)
        case .confirming: return progress(to: .confirming)
        case .ready:
            guard case .dialling = state else { return [] }
            state = .ready(dial)
            return [.setRestoresAtLaunch(true)]
        case .failed: return attemptEnded(failure, at: now)
        case .disconnected: return attemptEnded(nil, at: now)
        }
    }

    private mutating func progress(to progress: DialProgress) -> [Effect] {
        guard case .dialling(_, let run) = state else { return [] }
        state = .dialling(progress, run)
        return []
    }

    private mutating func attemptEnded(_ failure: Failure?, at now: Moment) -> [Effect] {
        switch state {
        case .ready(let dial):
            let run = Run(dial: dial, hasBeenReady: true, attempt: 0)
            if let failure, let reason = failure.reason,
               dropStreak.sessionEnded(reason: reason, ranSeconds: failure.ranSeconds, pictureSeconds: failure.pictureSeconds) == .stop {
                return stop(.keepsDropping, after: run)
            }
            return retryOrStop(run, after: failure, at: now)
        case .dialling(_, let run):
            return retryOrStop(run, after: failure, at: now)
        case .idle, .waiting, .gaveUp, .ended:
            return []
        }
    }

    private mutating func retryOrStop(_ run: Run, after failure: Failure?, at now: Moment) -> [Effect] {
        let reason = failure?.reason
        let isTerminal = SessionResume.isTerminal(reason: reason, cause: failure?.cause)
        // A dial the app made on its own is retried like a session that had been ready: nobody asked for it, so nobody is shown its first failure.
        let isRetried = SessionResume.failureAction(hasBeenReady: run.hasBeenReady, reason: reason, cause: failure?.cause) == .retrySilently
            || (!run.dial.intent.isByPerson && !isTerminal)
        return isRetried ? armNextRung(run, at: now) : stop(.failed(reason), after: run)
    }

    private mutating func stop(_ ending: Ending, after run: Run) -> [Effect] {
        state = .ended(ending, hasBeenReady: run.hasBeenReady, attempt: run.attempt)
        // Nothing will dial this Mac again, so the next launch must not open on it.
        return run.isAppsOwnDoing ? [.setRestoresAtLaunch(false)] : []
    }

    /// Only for a dial this lifecycle asked for. One the app announced is certain by then, and a handover among them still has its old wire up, which a rung armed here would be dialling over.
    mutating func dialUnavailable(at now: Moment) -> [Effect] {
        guard case .dialling(.starting, let run) = state, run.dial.intent.isAskedForByLifecycle else { return [] }
        return armNextRung(run, at: now)
    }

    mutating func end(_ ending: Ending) -> [Effect] {
        switch state {
        case .idle, .ended(.byPerson, _, _): return []
        case .ended where ending != .byPerson: return []
        case .dialling, .ready, .waiting, .gaveUp, .ended: break
        }
        let effects = cancellingTimer()
        state = .ended(ending, hasBeenReady: hasBeenReady, attempt: reconnectAttempt)
        return effects
    }

    /// The app closes the wire itself, so the redial is owed from here and the wire's own goodbye finds nothing left to move.
    mutating func appEndedSession(at now: Moment) -> [Effect] {
        switch state {
        case .ready(let dial):
            return armNextRung(Run(dial: dial, hasBeenReady: true, attempt: 0), at: now)
        case .dialling(_, var run):
            run.since = nil
            return armNextRung(run, at: now)
        case .idle, .waiting, .gaveUp, .ended:
            return []
        }
    }
}
