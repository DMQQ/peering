import Foundation

/// One archived log line, written so a person can read the export without a tool.
public enum DiagnosticLogLine {
    public static func format(date: Date, category: String, level: String, message: String) -> String {
        let stamp = date.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: true).timeZone(separator: .omitted))
        // A message with a newline would read as several entries.
        let single = message.replacingOccurrences(of: "\n", with: " ⏎ ")
        return "\(stamp) \(level) [\(category)] \(single)"
    }
}
