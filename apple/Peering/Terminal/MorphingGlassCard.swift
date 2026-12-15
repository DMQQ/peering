import SwiftUI

/// A glass button that bursts open into a card and snaps back, the way the system's confirmation does in Photos. One glass bubble whose size and corner radius spring from the button to the card, pinned to the corner it grew from, with the card's contents springing up inside it. Absolute: the button keeps its own `size` square in the layout and the card is an overlay on it, so opening shifts nothing.
struct MorphingGlassCard<Glyph: View, Card: View>: View {
    @Binding var isOpen: Bool
    /// The corner the card grows from and stays pinned to.
    let anchor: UnitPoint
    var size: CGFloat = 52
    var cardRadius: CGFloat = 40
    var tint: Color?
    /// False when something else opens the card, as the toolbar's own button does: nothing is drawn until it is open.
    var showsButton = true
    /// Where the bubble sits while closed, relative to its open place, for a trigger that lives outside this view's bounds.
    var restingOffset: CGSize = .zero
    let accessibilityLabel: String
    @ViewBuilder let glyph: Glyph
    @ViewBuilder let card: Card

    /// The card's own size, measured from a hidden copy, because a frame cannot animate to "whatever the content needs".
    @State private var cardSize = CGSize(width: 300, height: 180)
    /// Width and height open on their own springs, the width first and the height trailing, so the glass swells like a bubble and not evenly.
    @State private var widthIsOpen = false
    @State private var heightIsOpen = false

    /// Quick, and damped hard: the glass settles with a hint of give, not a bounce.
    static var morph: Animation { .spring(response: 0.3, dampingFraction: 0.86) }

    private var alignment: Alignment {
        Alignment(horizontal: anchor.x == 0 ? .leading : .trailing, vertical: anchor.y == 0 ? .top : .bottom)
    }

    var body: some View {
        Color.clear
            .frame(width: size, height: size)
            .overlay(alignment: alignment) { bubble }
            .zIndex(isOpen ? 1 : 0)
            .onChange(of: isOpen) { _, open in
                // The same springs both ways, the exit a touch stiffer so it is away as fast as it came: a slower close read as lag.
                if open {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) { widthIsOpen = true }
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.84).delay(0.03)) { heightIsOpen = true }
                } else {
                    withAnimation(.spring(response: 0.27, dampingFraction: 0.92)) {
                        widthIsOpen = false
                        heightIsOpen = false
                    }
                }
            }
    }

    private var bubble: some View {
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
        .glassSurface(in: shape, tint: tint)
        .opacity(showsButton || isOpen ? 1 : 0)
        .offset(isOpen ? .zero : restingOffset)
        .background(alignment: alignment) {
            card.fixedSize().hidden().onGeometryChange(for: CGSize.self, of: \.size) { cardSize = $0 }
        }
    }
}
