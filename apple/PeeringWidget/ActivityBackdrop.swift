import SwiftUI

/// The Mac's own wallpaper behind the whole card, darkened only enough for white words to read. A card with no Mac of its own (SSH) takes a known Mac's.
struct ActivityBackdrop: View {
    let hostID: String?

    /// A Live Activity with an image larger than itself is not drawn at all. This one is drawn at a point a pixel, and blurred past telling.
    private static let maxPixels = 160

    private var wallpaper: CGImage? {
        ([hostID].compactMap(\.self) + SharedStore.knownMacs.map(\.id))
            .lazy
            .compactMap { WidgetWallpaper.image(hostID: $0, maxPixels: Self.maxPixels) }
            .first
    }

    var body: some View {
        WallpaperBackdrop(wallpaper: wallpaper, style: .ambient)
            .clipped()
            .accessibilityHidden(true)
    }
}
