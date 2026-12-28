import Foundation
import RemoteCore

/// Where a session with one Mac is in its life, from its first dial through every redial to its end. One value per Mac that outlives each dial, so nothing about the session's past is copied onto the next attempt, and what a dial is for travels with the dial.
public struct SessionLifecycle: Sendable, Equatable {
    public enum DialIntent: Sendable, Equatable, CaseIterable {
        /// The person opened this Mac.
        case open
        /// The person chose to displace the phone that is using this Mac.
        case takeOver
        /// The app, after a drop or a failed attempt.
        case resume
        /// The app, putting the last Mac back at launch.
        case restore
        /// The app, as it comes back to the front.
        case returnFromBackground
        /// The app, moving a session onto another path.
        case handover

        public var isByPerson: Bool { self == .open || self == .takeOver }

        /// Asked for by an effect, where the others are announced by the app as it makes them.
        public var isAskedForByLifecycle: Bool { self == .resume || self == .returnFromBackground }
    }

    public struct Dial: Sendable, Equatable {
        public let intent: DialIntent
        /// Counts this Mac's dials, so an event from a wire that has been replaced is told from the current one's.
        public let number: Int
    }

    public enum DialProgress: Sendable, Equatable {
        /// Asked for, with no word from the wire yet.
        case starting
        case reaching
        case securing
        case confirming
    }

    /// A run of attempts at the Mac, and what it has behind it.
    public struct Run: Sendable, Equatable {
        /// The dial in flight, or the last one made while a redial is waited for.
        public var dial: Dial
        public var hasBeenReady: Bool
        /// Rungs of the ladder used so far.
        public var attempt: Int
        /// When the run began, which ``SessionResume/Ladder/window`` is measured from. Nil for a connection the person opened that has not failed.
        public var since: ContinuousClock.Instant?
        /// Set on a dial the comeback watch made, with the moment the Mac was given up on, so a failure of it does not start the watch over.
        public var comebackSince: ContinuousClock.Instant?
        /// The app came back to the front during this run, or its dial was made for the return. The dial's intent alone cannot say it: a return can find a dial in flight or a wait it may not cut short, and the next rung is a plain resume.
        public var metAppReturn = false

        var isAppsOwnDoing: Bool { hasBeenReady || !dial.intent.isByPerson }

        /// One question, whether the Mac is back, asked quietly: no screen returns to reconnecting for the length of each one.
        var isComebackWatchDial: Bool { comebackSince != nil }
    }

    public enum Wait: Sendable, Equatable {
        case armed(until: Date)
        /// The wait ran out while the app was away, so the dial is owed on its return.
        case held
    }

    public struct GaveUp: Sendable, Equatable {
        public var at: ContinuousClock.Instant
        public var hasBeenReady: Bool
        public var attempt: Int
        /// The Mac is still dialled once in a while, which is only done for one that had been ready and only while its window lasts.
        public var isWatchingForMac: Bool
    }

    public enum Ending: Sendable, Equatable {
        /// Disconnect, a closed tab or a declined pairing.
        case byPerson
        /// The Mac said it is stopping.
        case byMac
        /// The relay refused the session because the allowance is spent.
        case allowanceSpent
        /// A connection the person opened that failed, or a failure another dial cannot fix.
        case failed(ClientSession.FailureReason?)
        /// The session came up and died again and again. See ``DropStreak``.
        case keepsDropping
    }

    public enum State: Sendable, Equatable {
        case idle
        case dialling(DialProgress, Run)
        /// Holds the dial that arrived, whose intent says whether the app put the session back.
        case ready(Dial)
        case waiting(Wait, Run)
        case gaveUp(GaveUp)
        case ended(Ending, hasBeenReady: Bool, attempt: Int)
    }

    /// One moment on both clocks: waits and windows are measured on the first, and the second is what a countdown on screen is drawn from.
    public struct Moment: Sendable, Equatable {
        public let instant: ContinuousClock.Instant
        public let date: Date

        public init(instant: ContinuousClock.Instant, date: Date) {
            self.instant = instant
            self.date = date
        }
    }

    public internal(set) var state: State = .idle
    /// Lives through ready, unlike a run: it counts sessions, not attempts. A connection the person opens starts it over.
    public internal(set) var dropStreak = DropStreak()
    public internal(set) var isAppInBackground: Bool
    /// The number of the last dial made, which is the only wire whose events are this session's.
    public internal(set) var dialNumber = 0
    public let ladder: SessionResume.Ladder

    public init(ladder: SessionResume.Ladder = .standard, isAppInBackground: Bool = false) {
        self.ladder = ladder
        self.isAppInBackground = isAppInBackground
    }
}
