import Foundation

/// What to do when the picture was asked for and no frame has come back.
public enum PictureResumeWatchdog {
    public enum Step: Equatable, Sendable {
        /// Ask again and ask for a keyframe: the Mac may have missed the first request.
        case askAgain
        /// The video connection itself may be the dead one, so open a fresh one.
        case reopenConnection
        case giveUp
    }

    public static let waits: [Duration] = [.seconds(3), .seconds(4)]

    /// `attempt` counts the nudges already made, from zero.
    public static func step(afterAttempts attempt: Int) -> Step {
        switch attempt {
        case 0: return .askAgain
        case 1: return .reopenConnection
        default: return .giveUp
        }
    }
}
