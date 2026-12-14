import SwiftUI

/// The session's status light: a bead of glass in the state's colour. No glow: a coloured shadow reads as sloppy at this size.
struct StatusDot: View {
    let tint: Color
    var size: CGFloat = 9

    /// Erased for the same reason as ``MacThumbnail``: it sits inside deep row and pill types.
    var body: some View { AnyView(bead) }

    private var bead: some View {
        Color.clear
            .frame(width: size, height: size)
            .glassLight(tint: tint)
    }
}

#if DEBUG
#Preview("Connected, state blue", traits: .sizeThatFitsLayout) {
    StatusDot(tint: ColorPalette.accent)
        .padding()
        .background(ColorPalette.backdrop)
}

#Preview("Live, green", traits: .sizeThatFitsLayout) {
    StatusDot(tint: .green)
        .padding()
        .background(ColorPalette.backdrop)
}

#Preview("Reconnecting, caution", traits: .sizeThatFitsLayout) {
    StatusDot(tint: ColorPalette.caution)
        .padding()
        .background(ColorPalette.backdrop)
}

#Preview("Small", traits: .sizeThatFitsLayout) {
    StatusDot(tint: .green, size: 6)
        .padding()
        .background(ColorPalette.backdrop)
}
#endif
