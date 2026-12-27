/// How the Mac waits for an application it was asked to open: it looks until the application has something to capture and asks for the switch once. Pure: the host reads the capturability and the clock and hands them in.
public struct LaunchedSourceWait: Sendable {
    public enum Step: Sendable, Equatable {
        case wait
        case switchNow
        /// Over, whether the switch was asked for or the application never had a window: nothing more is asked.
        case giveUp
    }

    /// As long as the phone shows a launch as pending. A switch later than that is one the phone no longer takes for its own.
    public static let patience: Duration = .seconds(PendingLaunches.timeout)
    public static let interval: Duration = .milliseconds(150)

    private let deadline: ContinuousClock.Instant
    private var isOver = false

    public init(startedAt start: ContinuousClock.Instant) {
        deadline = start + Self.patience
    }

    public mutating func look(_ capturability: SourceCapturability, at now: ContinuousClock.Instant) -> Step {
        guard !isOver else { return .giveUp }
        if capturability != .notCapturable {
            isOver = true
            return .switchNow
        }
        guard now < deadline else {
            isOver = true
            return .giveUp
        }
        return .wait
    }
}
