import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

/// Shared by the source list and the settings panel. One shape at two sizes: every number is a ratio of `size` (the shipped 42-point value over 42), so the picker's 60-point grid keeps the same corner and padding.
struct ApplicationIcon: View {
    let data: Data?
    let fallback: String

    var size: CGFloat = 42
    /// The faint tile behind the artwork. Off where icons sit loose in a grid, as on the Mac's own Launchpad.
    var showsTile = true

    private var corner: CGFloat { size * (11.0 / 42.0) }

    var body: some View {
        Group {
            if let data, let image = IconImages.image(for: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    // A Mac icon's artwork fills about 824 of its 1024 points; the rest is transparent margin, which the tile showed as a ring.
                    .scaleEffect(1024.0 / 824.0)
            } else {
                Image(systemName: fallback)
                    .font(.system(size: size * (20.0 / 42.0), weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(size * (8.0 / 42.0))
            }
        }
        .frame(width: size, height: size)
        .background(
            .white.opacity(showsTile && data == nil ? 0.07 : 0),
            in: RoundedRectangle(cornerRadius: corner, style: .continuous)
        )
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}

/// Icons decoded once. Decoding the PNG in every body made the Apps panel stutter as it opened: its first layout passes redraw every icon.
@MainActor
enum IconImages {
    private static let cache = NSCache<NSData, UIImage>()

    /// Decodes ahead of the first draw, off the main actor.
    static func prepare(_ icons: [Data]) {
        let missing = icons.filter { cache.object(forKey: $0 as NSData) == nil }
        guard !missing.isEmpty else { return }
        Task {
            for data in missing {
                guard let image = await UIImage(data: data)?.byPreparingForDisplay() else { continue }
                cache.setObject(image, forKey: data as NSData)
            }
        }
    }

    static func image(for data: Data) -> UIImage? {
        if let cached = cache.object(forKey: data as NSData) { return cached }
        guard let decoded = UIImage(data: data) else { return nil }
        let image = decoded.preparingForDisplay() ?? decoded
        cache.setObject(image, forKey: data as NSData)
        return image
    }
}
