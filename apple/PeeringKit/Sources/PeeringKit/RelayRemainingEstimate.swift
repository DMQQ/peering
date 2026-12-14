import Foundation

extension RelayAllowance {
    /// The figure the home screen shows. The relay's number is a baseline taken at one moment, so only relayed time after `report.receivedAt` comes off it; the phone's own sum is the fallback when the relay has not spoken this window.
    public static func secondsRemaining(
        allowance: TimeInterval?,
        report: RelayRemainingReport?,
        records: [ClientSessionRecord],
        windowStart: Date,
        liveRelaySegments: [DateInterval],
        now: Date
    ) -> TimeInterval? {
        guard let allowance else { return nil }
        guard let report, windowNumber(at: report.receivedAt) == windowNumber(at: now) else {
            return secondsRemaining(
                allowance: allowance,
                records: records,
                windowStart: windowStart,
                liveRelaySegments: liveRelaySegments
            )
        }
        if report.seconds == 0 { return 0 }
        guard now > report.receivedAt else { return report.seconds }
        let sinceReport = DateInterval(start: report.receivedAt, end: now)
        let spent = liveRelaySegments.reduce(0) { total, stretch in
            guard let shared = stretch.intersection(with: sinceReport) else { return total }
            return total + shared.duration
        }
        return max(0, report.seconds - spent)
    }
}

/// When the app asks the relay what is left, and about which Mac.
public enum RelayRemainingAskPolicy {
    public static let minimumInterval: TimeInterval = 60

    /// Never while a relayed session is live: the session's own answer would race this one, and the estimate already subtracts its time.
    public static func shouldAsk(
        isMetered: Bool,
        hasIdentity: Bool,
        macID: String?,
        relayedSessionLive: Bool,
        lastAskedAt: Date?,
        now: Date
    ) -> Bool {
        guard isMetered, hasIdentity, macID != nil, !relayedSessionLive else { return false }
        guard let lastAskedAt else { return true }
        return now.timeIntervalSince(lastAskedAt) >= minimumInterval
    }

    /// The relay answers the smaller of the client's and the Mac's remaining time, so it is asked about the Mac the user is likeliest to connect to.
    public static func macToAsk(paired: [String], lastConnected: [String: Date]) -> String? {
        paired.max { (lastConnected[$0] ?? .distantPast) < (lastConnected[$1] ?? .distantPast) }
    }
}
