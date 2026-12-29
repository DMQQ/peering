import Foundation

/// What a folder that is slow to answer is probably waiting for. The phone cannot see the Mac's permission question, so it is only mentioned for a folder macOS asks about and that has not been read yet.
public enum FolderWait: Sendable, Equatable {
    case mayNeedPermission
    case slow

    /// - Parameter alreadyRead: the folders this session has listed. macOS asks once for all of Desktop, so one listing under it answers for the rest.
    public init(path: String?, home: String?, alreadyRead: some Sequence<String>) {
        guard let path, let asked = Self.permissionRoot(of: path, home: home),
              !alreadyRead.contains(where: { Self.permissionRoot(of: $0, home: home) == asked })
        else {
            self = .slow
            return
        }
        self = .mayNeedPermission
    }

    /// The folder macOS asks about on behalf of everything in it, or nil where it asks nothing.
    private static func permissionRoot(of path: String, home: String?) -> String? {
        let parts = path.split(separator: "/")
        if parts.count >= 2, parts[0] == "Volumes" { return "/Volumes/\(parts[1])" }
        guard let home else { return nil }
        let key = FolderAccessSlots.key(for: path, home: home)
        return FolderAccessSlots.protectedFolders.contains { key == home + "/" + $0 } ? key : nil
    }
}
