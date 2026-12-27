import Foundation

/// One archived log line, written so a person can read the export without a tool.
public enum DiagnosticLogLine {
    public static func format(date: Date, category: String, level: String, message: String) -> String {
        let stamp = date.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: true).timeZone(separator: .omitted))
        // A message with a newline would read as several entries.
        let single = message.replacingOccurrences(of: "\n", with: " ⏎ ")
        return "\(stamp) \(level) [\(category)] \(single)"
    }

    /// The archive's text with every line where it happened. An entry the store shows late is written by a later read than the entries after it, so the file is in order of writing, not of time.
    public static func inTimeOrder(_ text: String) -> String {
        var keyed: [(stamp: Substring, position: Int, line: Substring)] = []
        var lastStamp: Substring = ""
        for (position, line) in text.split(separator: "\n", omittingEmptySubsequences: true).enumerated() {
            if let stamp = stamp(of: line) { lastStamp = stamp }
            keyed.append((lastStamp, position, line))
        }
        // The position breaks ties, so entries of one millisecond keep the order the store gave them.
        keyed.sort { ($0.stamp, $0.position) < ($1.stamp, $1.position) }
        return keyed.map { $0.line + "\n" }.joined()
    }

    /// The time a line starts with: fixed width and in UTC, so it sorts as text.
    private static func stamp(of line: Substring) -> Substring? {
        let stamp = line.prefix(24)
        let bytes = Array(stamp.utf8)
        guard bytes.count == 24, bytes[4] == UInt8(ascii: "-"), bytes[10] == UInt8(ascii: "T"), bytes[23] == UInt8(ascii: "Z") else { return nil }
        return stamp
    }
}
