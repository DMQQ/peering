import SwiftUI

@available(iOS 26.0, *)
extension MorphingGlassCard {
    /// The button and the card as one piece of the system's glass: they share an id inside one container, so when one replaces the other the glass stretches from the circle to the card and settles, as a menu does out of its button.
    var liquidBubble: some View {
        let glass = Glass.regular.tint(tint ?? ColorPalette.glassBlackTint)
        let buttonGlass = Glass.regular.tint(buttonTint ?? tint ?? ColorPalette.glassBlackTint)
        return GlassEffectContainer {
            ZStack(alignment: alignment) {
                if isOpen {
                    // Its own container, so a glass button inside the card stays a pill and does not melt into the bubble.
                    GlassEffectContainer { card }
                        .fixedSize()
                        .glassEffect(glass, in: RoundedRectangle(cornerRadius: cardRadius, style: .continuous))
                        .glassEffectID("bubble", in: glassSpace)
                        // Opened from a button elsewhere, there is no shape here to stretch from, so the card condenses out of the glass instead.
                        .glassEffectTransition(showsButton ? .matchedGeometry : .materialize)
                        // The words wait for the glass to grow round them, and leave before it shrinks.
                        .transition(.asymmetric(
                            insertion: .opacity.animation(.easeOut(duration: 0.2).delay(0.1)),
                            removal: .opacity.animation(.easeIn(duration: 0.08))
                        ))
                } else if showsButton {
                    Button { withAnimation(Self.morph) { isOpen = true } } label: {
                        glyph
                            .frame(width: size, height: size)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .glassEffect(buttonGlass.interactive(), in: Circle())
                    .glassEffectID("bubble", in: glassSpace)
                    .accessibilityLabel(accessibilityLabel)
                }
            }
        }
    }
}
