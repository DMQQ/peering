import CoreGraphics
import Foundation
import ImageIO

/// Each Mac's wallpaper, small, in the app group: the app writes it (see `WallpaperStore`), the widgets draw the Mac with it.
nonisolated enum WidgetWallpaper {
    /// Wide enough for a large widget at 3x, small enough to decode well inside a widget's memory limit.
    static let maxPixels = 720

    static func fileURL(hostID: String) -> URL? {
        let safe = hostID.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(String.init).joined()
        guard !safe.isEmpty else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedStore.suiteName)?
            .appending(path: "Library/Caches/Wallpapers", directoryHint: .isDirectory)
            .appending(path: "\(safe).jpg")
    }

    /// Smaller than stored where it is drawn small, so a large widget with several Macs stays inside its memory limit.
    static func image(hostID: String, maxPixels: Int = maxPixels) -> CGImage? {
        guard let url = fileURL(hostID: hostID),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil)
        else { return nil }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
            kCGImageSourceShouldCacheImmediately: true,
        ] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options)
    }
}
