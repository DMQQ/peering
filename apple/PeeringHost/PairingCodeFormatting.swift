import AppKit
import PeeringKit

func formattedPairingCode(_ code: String) -> String {
    guard code.count == 6 else { return code }
    let middle = code.index(code.startIndex, offsetBy: 3)
    return "\(code[code.startIndex..<middle]) \(code[middle...])"
}

/// Drawn with the app's mark in the middle; see ``BrandedQR``.
@MainActor
func qrCodeImage(encoding payload: String) -> NSImage? {
    if let cached = QRCodeCache.images.object(forKey: payload as NSString) { return cached }
    let logo = NSApplication.shared.applicationIconImage.cgImage(forProposedRect: nil, context: nil, hints: nil)
    guard let bitmap = BrandedQR.image(for: payload, logo: logo) else { return nil }
    let image = NSImage(cgImage: bitmap, size: NSSize(width: bitmap.width, height: bitmap.height))
    QRCodeCache.images.setObject(image, forKey: payload as NSString)
    return image
}

@MainActor
private enum QRCodeCache {
    static let images: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 4
        return cache
    }()
}
