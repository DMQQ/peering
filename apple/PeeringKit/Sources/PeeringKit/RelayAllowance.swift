import Foundation

/// The relay charges every connection a client ID opens to one counter, so this sums finished records and every live session.
public enum RelayAllowance {
    /// Seconds the relay is charging for in the window starting at `windowStart`. Only relayed sessions count: LAN spends nothing, and a punched direct path still spends because the relay splices the control channel. Counts the time inside the window, not sessions that began in it (see ``ClientSessionRecord/connectedSegments``).
    /// - Parameter liveRelaySegments: one stretch per live relay session, clipped the same way as finished ones.
    public static func secondsUsed(
        records: [ClientSessionRecord],
        windowStart: Date,
        liveRelaySegments: [DateInterval]
    ) -> TimeInterval {
        let window = DateInterval(start: windowStart, duration: windowLength)
        let recorded = records
            .filter { $0.path == .relay }
            .reduce(0) { total, record in
                total + record.connectedSegments.reduce(0) { $0 + overlap(of: $1, with: window) }
            }
        return recorded + liveRelaySegments.reduce(0) { $0 + overlap(of: $1, with: window) }
    }

    public static func secondsRemaining(
        allowance: TimeInterval?,
        records: [ClientSessionRecord],
        windowStart: Date,
        liveRelaySegments: [DateInterval]
    ) -> TimeInterval? {
        guard let allowance else { return nil }
        return max(0, allowance - secondsUsed(
            records: records,
            windowStart: windowStart,
            liveRelaySegments: liveRelaySegments
        ))
    }

    /// The relay's own number: `WINDOW_SECS` in `Relay/src/quota.rs`, one day.
    public static let windowLength: TimeInterval = 24 * 3_600

    /// Never negative, so a stretch outside the window takes nothing off the allowance.
    private static func overlap(of stretch: DateInterval, with window: DateInterval) -> TimeInterval {
        let began = max(stretch.start, window.start)
        let ended = min(stretch.end, window.end)
        return max(0, ended.timeIntervalSince(began))
    }

    /// Epoch seconds divided into days, as `Relay/src/quota.rs` does, so the meter and the server's counter turn over together.
    public static func windowNumber(at moment: Date) -> Double {
        (moment.timeIntervalSince1970 / windowLength).rounded(.down)
    }

    /// Not `startOfDay`, which agrees only in UTC: against local midnight the bar would show a fresh allowance while the relay still refuses.
    public static func windowStart(windowNumber: Double) -> Date {
        Date(timeIntervalSince1970: windowNumber * windowLength)
    }
}

/// What the relay said was left in the day's window when it set up a session. It is the relay's own counter, so it outranks the phone's sum of session clocks.
public struct RelayRemainingReport: Equatable, Sendable, Codable {
    public let seconds: TimeInterval
    public let receivedAt: Date

    public init(seconds: TimeInterval, receivedAt: Date) {
        self.seconds = seconds
        self.receivedAt = receivedAt
    }

    /// `nil` once the window has turned over, since the relay's counter reset and this number describes the last day.
    public func remaining(at moment: Date) -> TimeInterval? {
        guard RelayAllowance.windowNumber(at: receivedAt) == RelayAllowance.windowNumber(at: moment) else { return nil }
        return max(0, seconds - max(0, moment.timeIntervalSince(receivedAt)))
    }
}

public enum RelayTime {
    /// The hours form drops seconds: past an hour they are noise, and below it they matter as a session nears cut-off.
    public static func label(_ seconds: TimeInterval) -> String {
        let total = Int(max(0, seconds).rounded(.down))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        if hours > 0 {
            return minutes == 0 ? "\(hours)h" : "\(hours)h \(minutes)m"
        }
        if minutes > 0 {
            return "\(minutes)m \(total % 60)s"
        }
        return "\(total)s"
    }
}
