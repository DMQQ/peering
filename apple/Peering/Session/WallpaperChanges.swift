import Observation

/// Moves when a Mac's wallpaper is saved or deleted, so a card already on screen reads the file again. The home screen
/// stays alive under a session: told only of deletions, the card of a Mac just paired stayed empty until a relaunch.
@MainActor
@Observable
final class WallpaperChanges {
    static let shared = WallpaperChanges()

    private var counts: [String: Int] = [:]

    private init() {}

    func changed(hostID: String) { counts[hostID, default: 0] += 1 }

    /// For `task(id:)` in a view that draws `hostID`'s wallpaper.
    func taskID(for hostID: String) -> String { "\(hostID)#\(counts[hostID, default: 0])" }
}
