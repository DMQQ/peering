import Foundation

/// The line under a file's name for someone who is not a developer: what Finder would say, with no permission bits or link jargon.
public enum FileEntrySummary {
    public static func plain(isDirectory: Bool, isSymlink: Bool, size: Int64, modified: Date?) -> String {
        let date = modified?.formatted(date: .abbreviated, time: .omitted)
        if isSymlink { return String(localized: "Alias") }
        if isDirectory { return date ?? String(localized: "Folder") }
        let amount = size == 0 ? String(localized: "Empty") : size.formatted(.byteCount(style: .file))
        return [amount, date].compactMap { $0 }.joined(separator: " · ")
    }
}
