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

    /// An ease-out curve, quick off the mark and slowing into place, with no overshoot.
    static var morph: Animation { .timingCurve(0.22, 1, 0.36, 1, duration: 0.42) }

    private var alignment: Alignment {
        Alignment(horizontal: anchor.x == 0 ? .leading : .trailing, vertical: anchor.y == 0 ? .top : .bottom)
    }

    var body: some View {
        Color.clear
            .frame(width: size, height: size)
            .overlay(alignment: alignment) { bubble }
            .zIndex(isOpen ? 1 : 0)
            .onChange(of: isOpen) { _, open in
                if open {
                    withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.4)) { widthIsOpen = true }
                    withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.52).delay(0.04)) { heightIsOpen = true }
                } else {
                    // Both together and symmetric: the contents are gone by the time the glass is half its size, and it settles into the button without a trailing edge.
                    withAnimation(.timingCurve(0.45, 0, 0.2, 1, duration: 0.38)) {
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
            .animation(isOpen ? .easeOut(duration: 0.1) : .easeIn(duration: 0.15).delay(0.22), value: isOpen)
            card
                .fixedSize()
                .scaleEffect(isOpen ? 1 : 0.7, anchor: anchor)
                .opacity(isOpen ? 1 : 0)
                .allowsHitTesting(isOpen)
                .accessibilityHidden(!isOpen)
                .animation(isOpen ? .timingCurve(0.25, 1, 0.4, 1, duration: 0.4).delay(0.1) : .easeIn(duration: 0.16), value: isOpen)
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
