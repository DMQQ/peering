import Foundation

/// Lines for the top of an exported log that let it be read beside the other end's.
public enum DiagnosticHeader {
    /// The export stamps its lines in UTC and `log show` on a Mac prints local time, so the offset is what lines the two up.
    public static func timeZoneLine(_ zone: TimeZone = .current, at moment: Date = Date()) -> String {
        let seconds = zone.secondsFromGMT(for: moment)
        let minutes = abs(seconds) / 60
        let offset = String(format: "%@%02d:%02d", seconds < 0 ? "-" : "+", minutes / 60, minutes % 60)
        return "Time zone: UTC\(offset). The log lines below are in UTC."
    }

    /// The Mac's build as its hello gave it, for the phone's export and the phone's log.
    public static func macBuild(_ build: HostBuild?) -> String {
        guard let build else { return "not said by the Mac" }
        var parts: [String] = []
        switch (build.appVersion, build.appBuild) {
        case (let version?, let number?): parts.append("Peering \(version) (\(number))")
        case (let version?, nil): parts.append("Peering \(version)")
        case (nil, let number?): parts.append("Peering build \(number)")
        case (nil, nil): break
        }
        if let system = build.systemVersion { parts.append("system \(system)") }
        return parts.joined(separator: ", ")
    }
}
