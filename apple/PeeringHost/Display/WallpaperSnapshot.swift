import AppKit
import os

/// A small JPEG of the main display's wallpaper, for the phone's connecting screen.
enum WallpaperSnapshot {
    private static let log = Logger(subsystem: "pl.dmq.peering.host", category: "wallpaper")
    private static let longestSide: CGFloat = 1000

    /// Nil for a wallpaper that is not a still image, such as an aerial or a folder rotation that has no file yet.
    @MainActor
    static func make(_ done: @escaping @MainActor @Sendable (Data) -> Void) {
        guard let screen = NSScreen.main, let url = NSWorkspace.shared.desktopImageURL(for: screen) else { return }
        DispatchQueue.global(qos: .utility).async {
            guard let data = jpeg(from: url) else {
                log.notice("wallpaper at \(url.lastPathComponent, privacy: .public) could not be read as an image")
                return
            }
            DispatchQueue.main.async { done(data) }
        }
    }

    private static func jpeg(from url: URL) -> Data? {
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: longestSide,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options)
        else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.7])
    }
}
