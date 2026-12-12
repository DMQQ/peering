import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import os

/// The last frame seen from each Mac, kept so the next connection can open on it while the live picture is fetched.
enum LastPictureStore {
    private static let log = Logger(subsystem: "pl.dmq.peering", category: "last-picture")
    /// Small on purpose: it is shown blurred, and a full Retina frame on every disconnect is several megabytes written.
    private static let longestSide = 900

    static func save(_ image: CGImage, hostID: String) {
        let url = fileURL(hostID: hostID)
        DispatchQueue.global(qos: .utility).async {
            guard let small = downscaled(image),
                  let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
            else { return }
            CGImageDestinationAddImage(destination, small, [kCGImageDestinationLossyCompressionQuality: 0.6] as CFDictionary)
            if !CGImageDestinationFinalize(destination) { log.error("could not write the last picture") }
        }
    }

    static func load(hostID: String) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(fileURL(hostID: hostID) as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    private static func fileURL(hostID: String) -> URL {
        let safe = hostID.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(String.init).joined()
        return URL.cachesDirectory.appending(path: "last-picture-\(safe).jpg")
    }

    private static func downscaled(_ image: CGImage) -> CGImage? {
        let scale = min(1, CGFloat(longestSide) / CGFloat(max(image.width, image.height)))
        let width = Int(CGFloat(image.width) * scale), height = Int(CGFloat(image.height) * scale)
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
        ) else { return nil }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }
}

extension MacSession {
    /// Kept for the next connection's opening picture; nothing is written when no frame is on screen.
    func rememberLastPicture() {
        guard let hostID, let image = renderer.displayedPicture() else { return }
        LastPictureStore.save(image, hostID: hostID)
    }
}
