import Foundation
import RemoteCore

/// What the screens, the widgets and the Live Activity ask of a session, each answered from the one state.
extension SessionLifecycle {
    /// The dial whose wire the session is on: in flight or arrived.
    public var currentDial: Dial? {
        switch state {
        case .dialling(_, let run): run.dial
        case .ready(let dial): dial
        case .idle, .waiting, .gaveUp, .ended: nil
        }
    }

    public var hasBeenReady: Bool {
        switch state {
        case .idle: false
        case .ready: true
        case .dialling(_, let run), .waiting(_, let run): run.hasBeenReady
        case .gaveUp(let gaveUp): gaveUp.hasBeenReady
        case .ended(_, let hasBeenReady, _): hasBeenReady
        }
    }

    /// A redial is owed: its wait is running, or it ran out while the app was away.
    public var isReconnecting: Bool {
        if case .waiting = state { return true }
        return false
    }

    public var hasGivenUpResuming: Bool {
        if case .gaveUp = state { return true }
        return false
    }

    /// The dial in flight, or the last one made, was the app's own and not one the person asked for. Not a dial the comeback watch makes, which is quiet.
    public var isComingBack: Bool {
        switch state {
        case .dialling(_, let run), .waiting(_, let run): !run.dial.intent.isByPerson && !run.isComebackWatchDial
        case .ready(let dial): !dial.intent.isByPerson
        case .idle, .gaveUp, .ended: false
        }
    }

    /// Also true when the Mac ended it: the app treats both as an end that is not put back.
    public var userEndedDeliberately: Bool {
        switch state {
        case .ended(.byPerson, _, _), .ended(.byMac, _, _), .ended(.allowanceSpent, _, _): true
        default: false
        }
    }

    public var reconnectAttempt: Int {
        switch state {
        case .idle, .ready: 0
        case .dialling(_, let run), .waiting(_, let run): run.attempt
        case .gaveUp(let gaveUp): gaveUp.attempt
        case .ended(_, _, let attempt): attempt
        }
    }

    public var nextReconnectAt: Date? {
        if case .waiting(.armed(let until), _) = state { return until }
        return nil
    }

    public var reconnectingSince: ContinuousClock.Instant? {
        switch state {
        case .dialling(_, let run), .waiting(_, let run): run.since
        case .idle, .ready, .gaveUp, .ended: nil
        }
    }

    public var gaveUpAt: ContinuousClock.Instant? {
        switch state {
        case .gaveUp(let gaveUp): gaveUp.at
        case .dialling(_, let run), .waiting(_, let run): run.comebackSince
        case .idle, .ready, .ended: nil
        }
    }

    /// A session that had been ready is up, or on its way back up.
    public var isResumingAfterDrop: Bool {
        switch state {
        case .ready: true
        case .dialling(_, let run), .waiting(_, let run): run.hasBeenReady
        case .idle, .gaveUp, .ended: false
        }
    }

    /// The app is bringing this session back on its own: after a drop, at launch, or on a return to the front. Not while the comeback watch asks whether a Mac it gave up on is back.
    public var isBeingPutBack: Bool {
        switch state {
        case .dialling(_, let run), .waiting(_, let run): run.isAppsOwnDoing && !run.isComebackWatchDial
        case .idle, .ready, .gaveUp, .ended: false
        }
    }

    /// A session that was not up when the app came back is being put back, with nothing lost in front of the person, until it is ready or nothing is coming.
    /// Also before the return is handled, while the app has not been said to be back: the return's dial is made a moment after the app is in front, and a screen that looks in that moment must be told the same.
    public var isReturningFromBackground: Bool {
        switch state {
        case .dialling(_, let run), .waiting(_, let run): isAppInBackground || run.metAppReturn
        case .idle, .ready, .gaveUp, .ended: false
        }
    }

    /// Counts as an open Mac. A first connection that failed and is being retried does not, so it spends none of the free plan's allowance, and neither does a dial nobody is shown.
    public var isLive: Bool {
        switch state {
        case .dialling: !isQuietDial
        case .ready: true
        case .waiting(_, let run): run.hasBeenReady
        case .idle, .gaveUp, .ended: false
        }
    }

    /// A dial the comeback watch made is in flight: one question, whether the Mac is back, that nobody is told about until it is answered. A code to confirm ends the quiet, since only the person can answer that.
    public var isQuietDial: Bool {
        if case .dialling(let progress, let run) = state { return run.isComebackWatchDial && progress != .confirming }
        return false
    }

    /// A dial is in flight that the person is told about.
    public var isDialling: Bool {
        if case .dialling = state { return !isQuietDial }
        return false
    }

    public var takesOver: Bool { currentDial?.intent == .takeOver }

    /// Whether a phase reported by dial `number`'s wire is this session's to show: the wire in use, or the failure that follows a Mac saying it is stopping. Anything else comes from a wire already replaced or closed.
    public func showsPhase(ofDial number: Int) -> Bool {
        guard number == dialNumber else { return false }
        switch state {
        case .dialling, .ready, .ended(.byMac, _, _), .ended(.allowanceSpent, _, _): return true
        case .idle, .waiting, .gaveUp, .ended: return false
        }
    }

    /// Whether what the wire just reported is put in front of the person, asked once the report has moved the session on from `before`. A quiet dial shows its arrival, a code to confirm, or a failure that ends the watch. Shown, each of its attempts put the connecting card over the list of Macs, and each failure replaced the one the person had read.
    public func showsWireReport(since before: SessionLifecycle) -> Bool {
        guard before.isQuietDial else { return true }
        switch state {
        case .dialling: return !isQuietDial
        case .ready, .ended: return true
        case .idle, .waiting, .gaveUp: return false
        }
    }

    public var activityCard: ActivityCard? {
        switch state {
        case .idle: nil
        // A comeback watch dial leaves the card where giving up put it.
        case .dialling(_, let run) where run.isComebackWatchDial: .lost
        case .dialling: isBeingPutBack ? .reconnecting : .connecting
        case .ready: .active
        case .waiting: isBeingPutBack ? .reconnecting : .lost
        case .gaveUp: .lost
        case .ended: userEndedDeliberately ? .ended : .lost
        }
    }
}
