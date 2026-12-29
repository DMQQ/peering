import Foundation

/// The words a folder page is titled with: the folder's name, and the trail of folders above it.
enum FolderTitle {
    /// Its own entry in the catalog: "Home" there is the keyboard's key, which German calls Pos1.
    private static var homeName: String { String(localized: "Home folder title", defaultValue: "Home") }

    /// The home folder by what it is rather than by the account's short name.
    static func title(of path: String?, floor: String?) -> String {
        guard let path else { return String(localized: "Files") }
        if path == floor { return homeName }
        return path == "/" ? "/" : (path as NSString).lastPathComponent
    }

    /// The folders above this one, nearest last, so a deep page says where it is and not only its own name.
    static func trail(of path: String?, floor: String?) -> String? {
        guard let path, path != floor, path.hasPrefix("/"), path != "/" else { return nil }
        var names: [String] = []
        var current = (path as NSString).deletingLastPathComponent
        while !current.isEmpty, current != "/" {
            names.append(current == floor ? homeName : (current as NSString).lastPathComponent)
            if current == floor { break }
            current = (current as NSString).deletingLastPathComponent
        }
        let trail = names.reversed().suffix(3).joined(separator: " › ")
        return trail.isEmpty ? nil : trail
    }
}
