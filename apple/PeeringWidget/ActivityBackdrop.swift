import SwiftUI

/// The Mac's wallpaper, sharp, on the card's right and fading into the dark under the words. A card with no Mac of its own (SSH) takes a known Mac's.
struct ActivityBackdrop: View {
    let hostID: String?

    /// A Live Activity with an image larger than itself is not drawn at all, so this stays under the 160 points the card can be.
    private static let maxPixels = 240

    private var wallpaper: CGImage? { Self.wallpaper(hostID: hostID) }

    static func wallpaper(hostID: String?) -> CGImage? {
        ([hostID].compactMap(\.self) + SharedStore.knownMacs.map(\.id))
            .lazy
            .compactMap { WidgetWallpaper.image(hostID: $0, maxPixels: maxPixels) }
            .first
    }

    var body: some View {
        GeometryReader { card in
            ZStack(alignment: .trailing) {
                ActivityPaint.paper
                if let wallpaper {
                    Image(decorative: wallpaper, scale: 1)
                        .resizable()
                        .scaledToFill()
                        .frame(width: card.size.width * 0.62, height: card.size.height)
                        .clipped()
                        .overlay {
                            LinearGradient(stops: [.init(color: ActivityPaint.paper, location: 0), .init(color: ActivityPaint.paper.opacity(0.5), location: 0.45), .init(color: ActivityPaint.paper.opacity(0.15), location: 1)], startPoint: .leading, endPoint: .trailing)
                        }
                }
            }
        }
        .accessibilityHidden(true)
    }
}
