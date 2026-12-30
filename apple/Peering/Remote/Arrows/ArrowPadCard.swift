import SwiftUI

/// Draws the card while its pad is open. A view of its own, so nothing else reads ``ArrowPad/isOpen``.
struct ArrowPadLayer: View {
    let pad: ArrowPad
    let side: ArrowPadPlace.Side
    let button: Anchor<CGRect>?
    let press: (ArrowKey) -> Void

    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    private var edge: CalloutShape.TipEdge {
        switch side {
        case .above: .bottom
        case .beside: .trailing
        }
    }

    var body: some View {
        GeometryReader { host in
            let size = ArrowPadCard.size(tip: edge)
            if let button, let place = ArrowPadPlace(button: host[button], host: host.size, card: size, side: side) {
                ZStack {
                    if pad.isOpen {
                        ArrowPadCard(tipOffset: place.tipOffset, edge: edge, press: press)
                            .transition(transition(from: place.scaleAnchor))
                    }
                }
                // Framed before it is moved, or the card would grow out of the place it was moved from.
                .frame(width: size.width, height: size.height)
                .offset(x: place.origin.x, y: place.origin.y)
                .animation(pad.isOpen ? .spring(response: 0.28, dampingFraction: 0.66) : .easeOut(duration: 0.14), value: pad.isOpen)
            }
        }
    }

    /// Opaque almost at once: faded in along the spring, the card was not seen for the first half of it and read as slow.
    private func transition(from anchor: UnitPoint) -> AnyTransition {
        guard !reducesMotion else { return .opacity }
        return .asymmetric(
            insertion: .scale(scale: 0.5, anchor: anchor).combined(with: .opacity.animation(.easeOut(duration: 0.06))),
            removal: .scale(scale: 0.8, anchor: anchor).combined(with: .opacity)
        )
    }
}

/// The four arrow keys, laid out as on a keyboard. The card stays up while they are pressed, and a held key repeats.
struct ArrowPadCard: View {
    let tipOffset: CGFloat
    let edge: CalloutShape.TipEdge
    let press: (ArrowKey) -> Void

    private static let key = CGSize(width: 58, height: 50)
    private static let gap: CGFloat = 6
    private static let padding: CGFloat = 12

    static func size(tip edge: CalloutShape.TipEdge) -> CGSize {
        let tip = CalloutShape.tipHeight
        return CGSize(
            width: key.width * 3 + gap * 2 + padding * 2 + (edge == .bottom ? 0 : tip),
            height: key.height * 2 + gap + padding * 2 + (edge == .bottom ? tip : 0)
        )
    }

    var body: some View {
        VStack(spacing: Self.gap) {
            arrow(.up)
            HStack(spacing: Self.gap) {
                arrow(.left)
                arrow(.down)
                arrow(.right)
            }
        }
        .padding(Self.padding)
        .padding(edge.padded, CalloutShape.tipHeight)
        .glassSurface(in: CalloutShape(tipOffset: tipOffset, edge: edge), tint: ColorPalette.glassRaisedTint)
    }

    private func arrow(_ key: ArrowKey) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return RepeatingKey(label: key.label, press: { press(key) }) { isDown in
            Image(systemName: key.symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(ColorPalette.ink)
                .frame(width: Self.key.width, height: Self.key.height)
                .background(.white.opacity(isDown ? 0.24 : 0.1), in: shape)
                .scaleEffect(isDown ? 0.94 : 1)
                .contentShape(shape)
        }
    }
}

#if DEBUG
#Preview("Over a dock") {
    ArrowPadCard(tipOffset: 60, edge: .bottom, press: { _ in })
        .padding()
        .background(ColorPalette.backdrop)
        .preferredColorScheme(.dark)
}

#Preview("Beside a rail") {
    ArrowPadCard(tipOffset: -20, edge: .trailing, press: { _ in })
        .padding()
        .background(ColorPalette.backdrop)
        .preferredColorScheme(.dark)
}
#endif
