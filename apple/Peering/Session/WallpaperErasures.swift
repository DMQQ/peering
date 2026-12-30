import Observation

/// Moves when a wallpaper is deleted, so a card already showing it reads the file again rather than keep the picture of a Mac just forgotten.
@MainActor
@Observable
final class WallpaperErasures {
    static let shared = WallpaperErasures()

    var count = 0

    private init() {}

    /// For `task(id:)` in a view that draws `hostID`'s wallpaper.
    func taskID(for hostID: String) -> String { "\(hostID)#\(count)" }
}
