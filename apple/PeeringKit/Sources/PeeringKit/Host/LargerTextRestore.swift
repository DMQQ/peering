/// What becomes of the record of a display's own mode after an attempt to put that mode back.
public enum LargerTextRestore {
    public enum Outcome: Sendable, Equatable {
        /// The display is in its own mode again and nothing is owed.
        case done
        /// The display refused; the record is kept for the next attempt.
        case retryLater
        /// There is no display to retry on in this run.
        case displayGone
    }

    public static func outcome(restored: Bool, displayOnline: Bool) -> Outcome {
        if restored { return .done }
        return displayOnline ? .retryLater : .displayGone
    }
}
