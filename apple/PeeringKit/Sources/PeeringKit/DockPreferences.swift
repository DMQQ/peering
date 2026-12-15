import Foundation

/// What the Mac's Dock keeps in its preferences, read for the apps pinned to it.
public enum DockPreferences {
    /// The bundle identifiers in `persistent-apps`, in the Dock's order. A spacer, a folder or a web link has none and is skipped, and an app listed twice counts once.
    public static func bundleIdentifiers(fromPersistentApps value: Any?) -> [String] {
        guard let tiles = value as? [[String: Any]] else { return [] }
        var seen = Set<String>()
        return tiles.compactMap { tile in
            guard let data = tile["tile-data"] as? [String: Any],
                  let bundle = data["bundle-identifier"] as? String,
                  !bundle.isEmpty,
                  seen.insert(bundle).inserted
            else { return nil }
            return bundle
        }
    }
}
