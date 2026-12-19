import Foundation

/// When the Mac app should tell its owner, in a notification, that an update is waiting. An app that sits in the menu bar is rarely quit, and an update downloaded in the background installs only on quit, so without this it waits for ever. One notification per version, and a repeat only if it was ignored for days.
public enum UpdateReminder {
    public static let repeatInterval: TimeInterval = 3 * 24 * 3600

    public struct Reminded: Equatable, Sendable {
        public let version: String
        public let at: Date

        public init(version: String, at: Date) {
            self.version = version
            self.at = at
        }
    }

    public static func isDue(version: String, last: Reminded?, now: Date) -> Bool {
        guard let last, last.version == version else { return true }
        return now.timeIntervalSince(last.at) >= repeatInterval
    }
}
