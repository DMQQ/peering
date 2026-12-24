import Foundation

/// When a free trial's "it ends soon" notice is due.
public enum TrialReminder {
    private static let daysAhead = 2

    /// The day of the trial the notice comes on; nil for a trial too short to have one.
    public static func day(trialDays: Int) -> Int? {
        trialDays > daysAhead ? trialDays - daysAhead : nil
    }

    public static func fireDate(start: Date, trialDays: Int) -> Date? {
        day(trialDays: trialDays).map { start.addingTimeInterval(TimeInterval($0) * 86_400) }
    }
}
