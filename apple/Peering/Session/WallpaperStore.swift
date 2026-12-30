import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import os
import PeeringKit

/// Each Mac's wallpaper as it last sent it, so the next connection can open on it before the Mac answers.
enum WallpaperStore {
    private nonisolated static let log = Logger(subsystem: "pl.dmq.peering", category: "wallpaper")
    /// One at a time, so a save already under way cannot bring back the picture of a Mac just forgotten.
    private nonisolated static let files = DispatchQueue(label: "pl.dmq.peering.wallpaper", qos: .utility)

    static func save(_ jpeg: Data, hostID: String) {
        let url = fileURL(hostID: hostID)
        files.async {
            // A Mac sends its wallpaper on every connection. An unchanged one keeps its prepared copy: dropping it left the next connecting screen on black until the picture was decoded again.
            guard (try? Data(contentsOf: url)) != jpeg else { return }
            do { try jpeg.write(to: url, options: .atomic) } catch {
                log.error("could not keep a Mac's wallpaper: \(error)")
                return
            }
            Task { @MainActor in WallpaperChanges.shared.changed(hostID: hostID) }
            // Replaced, never dropped first: a reconnect on screen lost its background and mark while the new one was decoded.
            Task { _ = await loadPrepared(hostID: hostID) }
            if shareWithWidgets(jpeg, hostID: hostID) { reloadWallpaperWidgets() }
        }
    }

    /// The app's copy, the widgets' copy and the one held in memory.
    @MainActor static func remove(hostID: String) {
        prepared[hostID] = nil
        WallpaperChanges.shared.changed(hostID: hostID)
        let copies = [fileURL(hostID: hostID), WidgetWallpaper.fileURL(hostID: hostID)].compactMap(\.self)
        // Waited for: the row drawn next reads the file again.
        files.sync {
            for url in copies where FileManager.default.fileExists(atPath: url.path()) {
                do { try FileManager.default.removeItem(at: url) } catch { log.error("could not delete a forgotten Mac's wallpaper: \(error)") }
            }
        }
        reloadWallpaperWidgets()
    }

    /// Copies wallpapers kept before the widgets drew them, once for each Mac.
    static func shareSavedWithWidgets(hostIDs: [String]) {
        let missing = hostIDs.compactMap { hostID -> (hostID: String, source: URL)? in
            guard let target = WidgetWallpaper.fileURL(hostID: hostID), !FileManager.default.fileExists(atPath: target.path()) else { return nil }
            return (hostID, fileURL(hostID: hostID))
        }
        guard !missing.isEmpty else { return }
        files.async {
            var sharedAny = false
            for item in missing {
                guard let jpeg = try? Data(contentsOf: item.source) else { continue }
                sharedAny = shareWithWidgets(jpeg, hostID: item.hostID) || sharedAny
            }
            if sharedAny { reloadWallpaperWidgets() }
        }
    }

    /// The widgets cannot read this app's caches, so each wallpaper is also kept small in the app group.
    private nonisolated static func shareWithWidgets(_ jpeg: Data, hostID: String) -> Bool {
        guard let target = WidgetWallpaper.fileURL(hostID: hostID) else { return false }
        guard let small = ImageDownsampling.jpeg(from: jpeg, maxPixels: WidgetWallpaper.maxPixels) else {
            log.error("a Mac's wallpaper could not be shrunk for the widgets")
            return false
        }
        do {
            try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try small.write(to: target, options: .atomic)
            return true
        } catch {
            log.error("could not share a Mac's wallpaper with the widgets: \(error)")
            return false
        }
    }

    /// Every widget that draws a Mac's wallpaper, the agents widget behind its chats included.
    private nonisolated static func reloadWallpaperWidgets() {
        PeeringWidgetKind.reload(.macs, .macStatus, .agents)
    }

    /// Prepared ahead, at launch for the Mac used last and when a Mac's row appears, so the connecting screen opens
    /// with its picture rather than on black while it is decoded.
    @MainActor private static var prepared: [String: Prepared] = [:]

    @MainActor static func cached(hostID: String) -> Prepared? { prepared[hostID] }

    @MainActor static func prepareAhead(hostID: String) async {
        guard prepared[hostID] == nil else { return }
        _ = await loadPrepared(hostID: hostID)
    }

    /// The wallpaper decoded, and a blurred copy made once. Off the main thread: decoding and a full-screen live blur on
    /// the tap that starts a connection made the connecting screen stutter in.
    /// Kept for ``cached(hostID:)``: one loader decoding only for itself left the screen that took over from it black while it decoded again.
    @MainActor static func loadPrepared(hostID: String) async -> Prepared? {
        let url = fileURL(hostID: hostID)
        let ready = await Task.detached(priority: .userInitiated) { decode(url) }.value
        if let ready { prepared[hostID] = ready }
        return ready
    }

    private nonisolated static func decode(_ url: URL) -> Prepared? {
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let sharp = CGImageSourceCreateImageAtIndex(source, 0, options),
              let blurred = blurredCopy(of: sharp)
        else { return nil }
        return Prepared(sharp: sharp, blurred: blurred)
    }

    /// The last Mac's picture, decoded before a relaunch draws its first frame: loaded after it, the cover opened on black. Once a launch.
    @MainActor static let atLaunch: Prepared? = {
        guard UserDefaults.standard.bool(forKey: SessionModel.resumeKey), let hostID = LastMacStore().lastMac?.hostID else { return nil }
        let ready = decode(fileURL(hostID: hostID))
        if let ready { prepared[hostID] = ready }
        return ready
    }()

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
