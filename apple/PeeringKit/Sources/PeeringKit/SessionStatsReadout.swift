import Foundation

/// The figures the session pill can show on request: the round trip, and the picture's frame rate and received bitrate. Off by default, see ``PreferenceKeys/showsPingInPill``.
public enum SessionStatsReadout {
    /// Nil when nothing is asked for, or nothing asked for has been measured yet.
    public static func line(
        showsPing: Bool,
        showsVideo: Bool,
        latencyMilliseconds: Double?,
        framesPerSecond: Double,
        kilobitsPerSecond: Double
    ) -> String? {
        var parts: [String] = []
        if showsPing, let latencyMilliseconds, latencyMilliseconds.isFinite, latencyMilliseconds >= 0 {
            parts.append("\(Int(latencyMilliseconds.rounded())) ms")
        }
        if showsVideo {
            parts.append("\(Int(max(0, framesPerSecond).rounded())) fps")
            parts.append(bitrate(kilobitsPerSecond))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// Kilobits under one megabit, megabits with one decimal above it.
    static func bitrate(_ kilobitsPerSecond: Double) -> String {
        let kbps = max(0, kilobitsPerSecond)
        guard kbps >= 1000 else { return "\(Int(kbps.rounded())) kbps" }
        return (kbps / 1000).formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "en_US_POSIX"))) + " Mbps"
    }
}
