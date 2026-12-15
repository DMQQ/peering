import SwiftUI

/// A glass button that grows into a card and folds back, the way the system's confirmation does in Photos. Absolute: the button keeps its own `size` square in the layout and the card is an overlay on it, so opening shifts nothing. On iOS 26 both are one glass shape and the system morphs it; before that the card scales out of the button's corner.
struct MorphingGlassCard<Glyph: View, Card: View>: View {
    @Binding var isOpen: Bool
    /// The corner the card grows from and stays pinned to.
    let anchor: UnitPoint
    var size: CGFloat = 52
    var cardRadius: CGFloat = 34
    var tint: Color?
    let accessibilityLabel: String
    @ViewBuilder let glyph: Glyph
    @ViewBuilder let card: Card

    @Namespace private var space

    private var alignment: Alignment {
        Alignment(horizontal: anchor.x == 0 ? .leading : .trailing, vertical: anchor.y == 0 ? .top : .bottom)
    }

    static var morph: Animation { .bouncy(duration: 0.5, extraBounce: 0.05) }

    var body: some View {
        Color.clear
            .frame(width: size, height: size)
            .overlay(alignment: alignment) { shapes }
    }

    @ViewBuilder
    private var shapes: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer { content(morphs: true) }
        } else {
            content(morphs: false)
        }
    }

    @ViewBuilder
    private func content(morphs: Bool) -> some View {
        if isOpen {
            if #available(iOS 26.0, *), morphs {
                card
                    .glassEffect(.regular.tint(tint ?? .white.opacity(0.10)), in: RoundedRectangle(cornerRadius: cardRadius, style: .continuous))
                    .glassEffectID("morph", in: space)
            } else {
                card
                    .glassSurface(in: RoundedRectangle(cornerRadius: cardRadius, style: .continuous), tint: tint ?? .white.opacity(0.10))
                    .transition(.scale(scale: 0.2, anchor: anchor).combined(with: .opacity))
            }
        } else {
            button(morphs: morphs)
        }
    }

    @ViewBuilder
    private func button(morphs: Bool) -> some View {
        let label = Button { withAnimation(Self.morph) { isOpen = true } } label: {
            glyph.frame(width: size, height: size).contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
        if #available(iOS 26.0, *), morphs {
            label
                .glassEffect(.regular.tint(tint).interactive(), in: Circle())
                .glassEffectID("morph", in: space)
        } else {
            label.glassSurface(in: Circle(), tint: tint).clipShape(Circle())
        }
    }
}
