/// The Mac's Touch ID dialog, as the window list names it.
public struct TouchIDDialog: Sendable, Equatable {
    public let processID: Int32
    public let windowID: UInt32

    public init(processID: Int32, windowID: UInt32) {
        self.processID = processID
        self.windowID = windowID
    }
}

/// Whether the Touch ID dialog is up, answered from the last look at the screen. A look for every key typed cost each key a full window list on the queue it arrived on.
///
/// Pure. The caller touches it on one queue.
public struct TouchIDDialogSight: Sendable {
    public enum Answer: Sendable, Equatable {
        /// No dialog on screen, or one whose password button was pressed already.
        case nothingToAdvance
        case unadvanced(TouchIDDialog)
        /// Not looked at recently enough to say: the caller looks now.
        case stale
    }

    private struct Look: Sendable {
        let dialog: TouchIDDialog?
        let time: ContinuousClock.Instant
    }

    /// How often the screen is looked at while a phone types.
    public static let lookIntervalMilliseconds = 250
    /// Two looks and a little, so one late look is no reason to look from the input queue.
    static let lifetime: Duration = .milliseconds(2 * lookIntervalMilliseconds + 100)
    /// How long the looking goes on after the last key.
    static let watchAfterTyping: Duration = .seconds(5)

    private var last: Look?
    private var lastTypedAt: ContinuousClock.Instant?
    /// One press per dialog: one that stays after it is not pressed again for every key.
    private var advanced: UInt32?

    public init() {}

    /// - Parameter time: when the screen was looked at, which can be before a look already reported.
    public mutating func saw(_ dialog: TouchIDDialog?, at time: ContinuousClock.Instant) {
        if let last, last.time > time { return }
        last = Look(dialog: dialog, time: time)
    }

    public func answer(at now: ContinuousClock.Instant) -> Answer {
        guard let last, now - last.time <= Self.lifetime else { return .stale }
        guard let dialog = last.dialog, dialog.windowID != advanced else { return .nothingToAdvance }
        return .unadvanced(dialog)
    }

    public mutating func advancing(_ dialog: TouchIDDialog) {
        advanced = dialog.windowID
    }

    public mutating func typed(at time: ContinuousClock.Instant) {
        lastTypedAt = time
    }

    /// Whether to go on looking. With nobody typing there is nothing a dialog could hold up.
    public func isWorthWatching(at now: ContinuousClock.Instant) -> Bool {
        guard let lastTypedAt else { return false }
        return now - lastTypedAt <= Self.watchAfterTyping
    }
}
