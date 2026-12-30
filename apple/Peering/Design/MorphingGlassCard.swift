import SwiftUI

/// A glass button that opens into a card and closes back into itself, as the system's menus do out of their buttons, pinned to the corner it grew from.
/// On iOS 26 the system's own glass morphs the one shape into the other (see `MorphingGlassCard+Liquid.swift`); earlier, one glass frame springs from the button's size to the card's.
/// Absolute: the button keeps its own `size` square in the layout and the card is an overlay on it, so opening shifts nothing.
struct MorphingGlassCard<Glyph: View, Card: View>: View {
    @Binding var isOpen: Bool
    /// The corner the card grows from and stays pinned to.
    let anchor: UnitPoint
    var size: CGFloat = 52
    var cardRadius: CGFloat = 40
    var tint: Color?
    /// The closed button's own colour, for a main action whose card is plain glass.
    var buttonTint: Color?
    /// False when something else opens the card, as the toolbar's own button does: nothing is drawn until it is open.
    var showsButton = true
    /// Before iOS 26, where the bubble sits while closed, relative to its open place, for a trigger that lives outside this view's bounds.
    var restingOffset: CGSize = .zero
    let accessibilityLabel: String
    @ViewBuilder let glyph: Glyph
    @ViewBuilder let card: Card

    /// Ties the button's glass to the card's, so the system morphs one into the other.
    @Namespace var glassSpace

    /// The card's own size, measured from a hidden copy, because a frame cannot animate to "whatever the content needs".
    @State private var cardSize = CGSize(width: 300, height: 180)
    /// Width and height open on their own springs, the width first and the height trailing, so the glass swells like a bubble and not evenly.
    @State private var widthIsOpen = false
    @State private var heightIsOpen = false

    /// Lands with some give, as a menu does. The frame fallback keeps stiffer springs of its own: two of them at this softness read as a wobble.
    static var morph: Animation { .spring(response: 0.34, dampingFraction: 0.8) }

    var alignment: Alignment {
        Alignment(horizontal: anchor.x == 0 ? .leading : .trailing, vertical: anchor.y == 0 ? .top : .bottom)
    }

    var body: some View {
        Color.clear
            .frame(width: size, height: size)
            .overlay(alignment: alignment) {
                if #available(iOS 26.0, *) { liquidBubble } else { frameBubble }
            }
            .zIndex(isOpen ? 1 : 0)
            .onChange(of: isOpen) { _, open in
                guard #unavailable(iOS 26.0) else { return }
                // The same springs both ways, the exit a touch stiffer so it is away as fast as it came: a slower close read as lag.
                if open {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.92)) { widthIsOpen = true }
                    withAnimation(.spring(response: 0.33, dampingFraction: 0.92)) { heightIsOpen = true }
                } else {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.96)) {
                        widthIsOpen = false
                        heightIsOpen = false
                    }
                }
            }
    }

    /// Before iOS 26: one glass frame whose size and corner radius spring from the button to the card, with the card's contents rising inside it.
    private var frameBubble: some View {
        let shape = RoundedRectangle(cornerRadius: heightIsOpen ? cardRadius : size / 2, style: .continuous)
        return ZStack(alignment: alignment) {
            Button { withAnimation(Self.morph) { isOpen = true } } label: {
                glyph
                    .frame(width: size, height: size)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .opacity(isOpen ? 0 : 1)
            .allowsHitTesting(!isOpen)
            .accessibilityHidden(isOpen || !showsButton)
            .accessibilityLabel(accessibilityLabel)
            .animation(isOpen ? .easeOut(duration: 0.1) : .easeIn(duration: 0.12).delay(0.1), value: isOpen)
            card
                .fixedSize()
                .scaleEffect(isOpen ? 1 : 0.95, anchor: anchor)
                .opacity(isOpen ? 1 : 0)
                .allowsHitTesting(isOpen)
                .accessibilityHidden(!isOpen)
                .animation(isOpen ? .easeOut(duration: 0.22).delay(0.06) : .easeIn(duration: 0.1), value: isOpen)
        }
        .frame(width: widthIsOpen ? cardSize.width : size, height: heightIsOpen ? cardSize.height : size, alignment: alignment)
        .clipShape(shape)
        .glassSurface(in: shape, tint: isOpen ? tint : buttonTint ?? tint)
        .opacity(showsButton || isOpen ? 1 : 0)
        .offset(isOpen ? .zero : restingOffset)
        .background(alignment: alignment) {
            card.fixedSize().hidden().onGeometryChange(for: CGSize.self, of: \.size) { cardSize = $0 }
        }
    }
}
