import Foundation

/// When the app may ask for an App Store rating. After the second real session: waiting for several over several days asked almost nobody, and the listing had no ratings.
public struct ReviewPromptPolicy: Sendable {
    public struct Tally: Codable, Equatable, Sendable {
        public var qualifyingSessions = 0
        public var lastAskedAt: Date?

        public init() {}

        public mutating func record(sessionDuration: TimeInterval) {
            guard sessionDuration >= ReviewPromptPolicy.minimumSessionDuration else { return }
            qualifyingSessions += 1
        }

        private static func slot(in defaults: UserDefaults) -> DefaultsSlot<Tally> {
            DefaultsSlot(key: PreferenceKeys.reviewPromptTally, defaults: defaults)
        }

        public static func load(from defaults: UserDefaults = .standard) -> Tally {
            slot(in: defaults).load().value ?? Tally()
        }

        public func save(to defaults: UserDefaults = .standard) {
            Self.slot(in: defaults).saveOrLog(self)
        }
    }

    /// Long enough to exclude a mistaken connect and a quick check.
    public static let minimumSessionDuration: TimeInterval = 120
    public static let minimumQualifyingSessions = 2
    /// Well inside Apple's own cap of three prompts per 365 days, so the system never swallows an ask we spent.
    public static let minimumDaysBetweenAsks: TimeInterval = 120 * 86_400
    /// Longer than ``SessionOfferPolicy/offerAfterSessionDelay`` so a subscription offer decided at the same teardown is shown first and this one then finds the paywall open.
    public static let askAfterSessionDelay: TimeInterval = 1.6

    public static func isDue(
        _ tally: Tally,
        hasPaywallOpen: Bool,
        hasPendingOffer: Bool,
        now: Date
    ) -> Bool {
        guard !hasPaywallOpen, !hasPendingOffer else { return false }
        guard tally.qualifyingSessions >= minimumQualifyingSessions else { return false }
        if let last = tally.lastAskedAt, now.timeIntervalSince(last) < minimumDaysBetweenAsks {
            return false
        }
        return true
    }
}
