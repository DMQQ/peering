import SwiftUI

/// The Mac's own wallpaper down the left of the card, with the agent's badge on it where there is one.
struct ActivityBackdrop: View {
    static let width: CGFloat = 96

    let hostID: String?
    /// Nil for the Mac itself: the wallpaper already says which Mac it is.
    let symbol: String?
    let hue: Color

    var body: some View {
        // The wallpaper is an overlay so that it takes the card's height rather than setting it.
        hue
            .overlay {
                if let hostID, let wallpaper = WidgetWallpaper.image(hostID: hostID, maxPixels: 480) {
                    Image(decorative: wallpaper, scale: 1)
                        .resizable()
                        .scaledToFill()
                }
            }
            .clipped()
            .overlay(alignment: .bottomLeading) {
                if let symbol {
                    ActivityBadge(symbol: symbol, hue: hue, size: 42)
                        .overlay {
                            RoundedRectangle(cornerRadius: ActivityBadge.corner(42), style: .continuous)
                                .strokeBorder(ActivityPaint.paper, lineWidth: 3)
                        }
                        .padding(10)
                }
            }
            .frame(width: Self.width)
            // The kind is in the glyph, which VoiceOver reads as a symbol name, so the words carry the state.
            .accessibilityHidden(true)
    }
}

struct ActivityBadge: View {
    let symbol: String
    let hue: Color
    var size: CGFloat = 34

    static func corner(_ size: CGFloat) -> CGFloat { size * 0.3 }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Self.corner(size), style: .continuous)
        let artwork = AgentArtwork.asset(for: symbol)
        // Claude's is a whole icon with its own background; the others are glyphs for the agent's colour.
        if artwork == "AgentClaude" {
            Image("AgentClaude")
                .resizable()
                .frame(width: size, height: size)
                .clipShape(shape)
        } else {
            Group {
                if let artwork {
                    Image(artwork).resizable().scaledToFit().frame(width: size * 0.6, height: size * 0.6)
                } else {
                    Image(systemName: symbol).font(.system(size: size * 0.45, weight: .bold))
                }
            }
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(hue, in: shape)
        }
    }
}
