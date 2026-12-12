import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import os

/// Each Mac's wallpaper as it last sent it, so the next connection can open on it before the Mac answers.
enum WallpaperStore {
    private static let log = Logger(subsystem: "pl.dmq.peering", category: "wallpaper")

    static func save(_ jpeg: Data, hostID: String) {
        let url = fileURL(hostID: hostID)
        Task { @MainActor in prepared[hostID] = nil }
        DispatchQueue.global(qos: .utility).async {
            do { try jpeg.write(to: url, options: .atomic) } catch { log.error("could not keep a Mac's wallpaper: \(error)") }
        }
    }

    /// Prepared ahead, when a Mac's row appears, so the connecting screen opens with its picture rather than on black
    /// while it is decoded.
    @MainActor private static var prepared: [String: Prepared] = [:]

    @MainActor static func cached(hostID: String) -> Prepared? { prepared[hostID] }

    @MainActor static func prepareAhead(hostID: String) async {
        guard prepared[hostID] == nil, let ready = await loadPrepared(hostID: hostID) else { return }
        prepared[hostID] = ready
    }

    /// The wallpaper decoded, and a blurred copy made once. Off the main thread: decoding and a full-screen live blur on
    /// the tap that starts a connection made the connecting screen stutter in.
    static func loadPrepared(hostID: String) async -> Prepared? {
        let url = fileURL(hostID: hostID)
        return await Task.detached(priority: .userInitiated) { () -> Prepared? in
            let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let sharp = CGImageSourceCreateImageAtIndex(source, 0, options),
                  let blurred = blurredCopy(of: sharp)
            else { return nil }
            return Prepared(sharp: sharp, blurred: blurred)
        }.value
    }

    /// A small decoded copy for a row's picture, off the main thread.
    static func thumbnail(hostID: String, maxPixels: Int = 240) async -> CGImage? {
        let url = fileURL(hostID: hostID)
        return await Task.detached(priority: .utility) { () -> CGImage? in
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            let options = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixels,
                kCGImageSourceShouldCacheImmediately: true,
            ] as CFDictionary
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options)
        }.value
    }

    struct Prepared: @unchecked Sendable {
        let sharp: CGImage
        let blurred: CGImage
    }

    /// Blurred small, since it is shown stretched behind everything: a quarter-size image blurs in a fraction of the time.
    private nonisolated static func blurredCopy(of image: CGImage) -> CGImage? {
        let small = CIImage(cgImage: image).transformed(by: CGAffineTransform(scaleX: 0.25, y: 0.25))
        let blurred = small.clampedToExtent().applyingGaussianBlur(sigma: 10).cropped(to: small.extent)
        return CIContext().createCGImage(blurred, from: small.extent)
    }

    private static func fileURL(hostID: String) -> URL {
        let safe = hostID.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(String.init).joined()
        return URL.cachesDirectory.appending(path: "wallpaper-\(safe).jpg")
    }
}
