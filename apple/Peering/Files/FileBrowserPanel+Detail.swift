import PeeringKit
import RemoteCore
import SwiftUI

extension FileBrowserPanel {
    /// The `..` row is a terminal's way up; a browser for everyone has a back button at the top instead.
    var upRowParent: String? { showsTechnicalDetail ? parent : nil }

    /// The mode bits, size and date, as `ls -l` orders them; the mode bits are terminal output so they use the terminal's face. A symlink says what it is, since its size is the length of its path. The `ls` fallback has neither mode nor size, so it gets no invented numbers.
    func detail(for entry: RemoteDirectoryEntry) -> Text {
        guard showsTechnicalDetail else {
            return Text(FileEntrySummary.plain(isDirectory: entry.isDirectory, isSymlink: entry.isSymlink, size: entry.size, modified: entry.modified))
                .font(.caption)
        }
        guard !entry.permissions.isEmpty else {
            let word = entry.isSymlink ? String(localized: "Symbolic link") : (entry.isDirectory ? String(localized: "Folder") : String(localized: "File"))
            return Text(word).font(.caption)
        }

        var parts: [String] = []
        if entry.isSymlink {
            parts.append(String(localized: "Symbolic link"))
        } else {
            // The empty file is named, not counted: every `byteCount` option answers zero as "Zero kB".
            parts.append(entry.size == 0 ? String(localized: "Zero bytes") : entry.size.formatted(.byteCount(style: .file)))
        }
        if let modified = entry.modified {
            parts.append(modified.formatted(date: .abbreviated, time: .omitted))
        }

        // Fonts are set on each run: a `.font` on the concatenation would lose the difference between the two faces.
        return Text(entry.permissions)
            .font(.system(size: 11, design: .monospaced))
            + Text(" · " + parts.joined(separator: " · "))
                .font(.caption)
    }
}
