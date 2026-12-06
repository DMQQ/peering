import Foundation
import RemoteCore

/// One folder's contents, for the two browsers this Mac serves.
enum DirectoryListing {
    static let maximumEntries = 2_000

    enum Outcome: Sendable {
        case entries([RemoteDirectoryEntry], truncated: Bool)
        case failure(String)
    }

    /// No size: mode bits and size both come from `attributesOfItem`.
    private static let entryKeys: Set<URLResourceKey> = [
        .isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey,
    ]

    static func entries(in directory: URL) -> Outcome {
        let urls: [URL]
        do {
            urls = try FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: Array(entryKeys),
                // Hidden entries are listed: the phone decides which to show.
                options: []
            )
        } catch {
            return .failure(message(for: error))
        }

        // Sorted here so every client agrees; `localizedStandardCompare` is the Finder's order.
        let entries = urls.compactMap(entry(for:)).sorted {
            $0.isDirectory == $1.isDirectory
                ? $0.name.localizedStandardCompare($1.name) == .orderedAscending
                : $0.isDirectory
        }
        // Cut after the sort, so the truncated list is the start of the real order.
        return .entries(
            Array(entries.prefix(maximumEntries)),
            truncated: entries.count > maximumEntries
        )
    }

    /// One row, or nothing for an entry that could not be described.
    private static func entry(for url: URL) -> RemoteDirectoryEntry? {
        guard let values = try? url.resourceValues(forKeys: entryKeys) else { return nil }

        let isSymlink = values.isSymbolicLink ?? false
        var isDirectory = values.isDirectory ?? false
        if isSymlink {
            // A link to a folder acts as a folder; `fileExists` follows the link.
            var pointsAtDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &pointsAtDirectory) {
                isDirectory = pointsAtDirectory.boolValue
            }
        }

        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)

        return RemoteDirectoryEntry(
            name: url.lastPathComponent,
            isDirectory: isDirectory,
            isSymlink: isSymlink,
            size: (attributes?[.size] as? NSNumber)?.int64Value ?? 0,
            permissions: modeString(from: attributes, isDirectory: isDirectory, isSymlink: isSymlink),
            modified: values.contentModificationDate
        )
    }

    private static func modeString(
        from attributes: [FileAttributeKey: Any]?,
        isDirectory: Bool,
        isSymlink: Bool
    ) -> String {
        guard let mode = (attributes?[.posixPermissions] as? NSNumber)?.intValue else { return "" }

        let type = isSymlink ? "l" : (isDirectory ? "d" : "-")
        var bits = ""
        for (mask, letter) in [
            (0o400, "r"), (0o200, "w"), (0o100, "x"),
            (0o040, "r"), (0o020, "w"), (0o010, "x"),
            (0o004, "r"), (0o002, "w"), (0o001, "x"),
        ] {
            bits += mode & mask != 0 ? letter : "-"
        }
        // setuid/setgid/sticky print over the execute bit: lowercase when it is set too.
        var characters = Array(bits)
        if mode & 0o4000 != 0 { characters[2] = mode & 0o100 != 0 ? "s" : "S" }
        if mode & 0o2000 != 0 { characters[5] = mode & 0o010 != 0 ? "s" : "S" }
        if mode & 0o1000 != 0 { characters[8] = mode & 0o001 != 0 ? "t" : "T" }
        return type + String(characters)
    }

    /// EPERM means declined or not yet asked, so the sentence names the setting rather than guessing.
    static func message(forErrno code: Int32) -> String {
        switch code {
        case EPERM, EACCES:
            return "Peering is not allowed to read this. Allow Peering in Files and Folders under Privacy and Security on the Mac."
        case ENOENT:
            return "That is no longer there."
        case ENOTDIR:
            return "Part of that path is not a folder."
        default:
            return NSError(domain: NSPOSIXErrorDomain, code: Int(code)).localizedDescription
        }
    }

    static func message(for error: any Error) -> String {
        let error = error as NSError
        if error.domain == NSCocoaErrorDomain {
            switch error.code {
            case NSFileReadNoPermissionError: return message(forErrno: EPERM)
            case NSFileNoSuchFileError: return message(forErrno: ENOENT)
            default: break
            }
        }
        if error.domain == NSPOSIXErrorDomain { return message(forErrno: Int32(error.code)) }
        return error.localizedDescription
    }
}
