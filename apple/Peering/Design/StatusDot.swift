import SwiftUI

/// The session's status light: a small lit bead rather than a flat dot, with a highlight and a glow in its own colour.
struct StatusDot: View {
    let tint: Color
    var size: CGFloat = 9

    /// Erased for the same reason as ``MacThumbnail``: it sits inside deep row and pill types.
    var body: some View { AnyView(bead) }

    private var bead: some View {
        Circle()
            .fill(RadialGradient(
                colors: [tint.mix(with: .white, by: 0.45), tint, tint.mix(with: .black, by: 0.25)],
                center: UnitPoint(x: 0.35, y: 0.3),
                startRadius: 0,
                endRadius: size * 0.75
            ))
            .overlay(alignment: .topLeading) {
                Ellipse()
                    .fill(.white.opacity(0.75))
                    .frame(width: size * 0.38, height: size * 0.26)
                    .blur(radius: size * 0.05)
                    .offset(x: size * 0.2, y: size * 0.12)
            }
            .overlay(Circle().inset(by: 0.25).stroke(.white.opacity(0.35), lineWidth: 0.5))
            .frame(width: size, height: size)
            .shadow(color: tint.opacity(0.7), radius: size * 0.45)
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
