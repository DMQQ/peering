import Foundation
import RemoteCore

extension SessionLifecycle {
    /// What ended an attempt, with what ``DropStreak`` needs when the session had been up.
    public struct Failure: Sendable, Equatable {
        public var reason: ClientSession.FailureReason?
        /// What the reason is too coarse to say. See ``SessionResume/isTerminal(reason:cause:)``.
        public var cause: ClientSession.FailureCause?
        public var ranSeconds: TimeInterval
        public var pictureSeconds: TimeInterval

        public init(
            reason: ClientSession.FailureReason?, cause: ClientSession.FailureCause? = nil, ranSeconds: TimeInterval = 0,
            pictureSeconds: TimeInterval = 0
        ) {
            self.reason = reason
            self.cause = cause
            self.ranSeconds = ranSeconds
            self.pictureSeconds = pictureSeconds
        }
    }

    public enum Event: Sendable, Equatable {
        /// The person asked for this Mac. Sent once the dial is certain to be made.
        case opened(takingOver: Bool)
        /// The app is putting the last Mac back at launch.
        case restoredAtLaunch
        /// The app is moving the session onto another path.
        case handedOver
        /// The wire of dial `dial` changed phase. `failure` says why for `.failed`.
        case wire(ClientSession.Phase, dial: Int, failure: Failure? = nil)
        /// The dial an effect asked for could not be made: nothing reaches the Mac now.
        case dialUnavailable
        case personEnded
        /// The app closed the session to put it back later: iOS ran out of background time, or the relay cut it.
        case appEndedSession
        case macAskedToStop
        case allowanceSpent
        case appEnteredBackground
        case appReturned(canDialNow: Bool)
        /// The wait an effect scheduled ran out.
        case redialTimerFired(pictureInPictureIsActive: Bool)
        /// The network or the list of Macs nearby changed, so a wait may be worth cutting short.
        case reachabilityChanged(canDialNow: Bool)
        case retryPressed
        /// The one thing still ticking when a dial has stopped answering, asking whether the run has outlasted its window.
        case reconnectWindowChecked
    }

    public enum Effect: Sendable, Equatable {
        case dial(Dial)
        /// One timer per Mac: a new wait is only ever asked for when none is running.
        case scheduleRedial(after: Duration)
        case cancelRedial
        /// The dial in flight is abandoned and its wire closed.
        case closeDial
        case tellActivity(ActivityCard)
        /// The person opened the Mac afresh: nothing kept from the session before belongs to this one.
        case clearCarriedState
        /// Whether the next launch opens on this Mac.
        case setRestoresAtLaunch(Bool)
    }

    /// What the Live Activity says about the session.
    public enum ActivityCard: Sendable, Equatable {
        case connecting
        case active
        case reconnecting
        case lost
        /// The card comes down.
        case ended
    }

    /// Moves the session and says what the app must do about it. Effects are in the order to perform them.
    public mutating func handle(_ event: Event, at now: Moment) -> [Effect] {
        let cardBefore = activityCard
        var effects = respond(to: event, at: now)
        if let card = activityCard, card != cardBefore { effects.append(.tellActivity(card)) }
        return effects
    }

    private mutating func respond(to event: Event, at now: Moment) -> [Effect] {
        switch event {
        case .opened(let takingOver): return open(takingOver ? .takeOver : .open, at: now)
        case .restoredAtLaunch: return restore(at: now)
        case .handedOver: return handOver(at: now)
        case .wire(let phase, let dial, let failure): return wireReported(phase, dial: dial, failure: failure, at: now)
        case .dialUnavailable: return dialUnavailable(at: now)
        case .personEnded: return end(.byPerson)
        case .macAskedToStop: return end(.byMac)
        case .allowanceSpent: return end(.allowanceSpent)
        case .appEndedSession: return appEndedSession(at: now)
        case .appEnteredBackground:
            isAppInBackground = true
            return []
        case .appReturned(let canDialNow): return appReturned(canDialNow: canDialNow, at: now)
        case .redialTimerFired(let pictureInPictureIsActive): return timerFired(pictureInPictureIsActive: pictureInPictureIsActive, at: now)
        case .reachabilityChanged(let canDialNow): return canDialNow ? dialEarly(at: now) : []
        case .retryPressed: return retry(at: now)
        case .reconnectWindowChecked: return checkWindow(at: now)
        }
    }
}
