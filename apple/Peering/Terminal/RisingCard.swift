import SwiftUI

/// A card leaving the + button at the bottom corner, or folding back into it: small and pulled toward the button, growing to its place. Cards farther from the button start farther away.
struct RisingCard: Transition {
    /// How many cards sit between this one and the button.
    var distance = 0

    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .scaleEffect(phase.isIdentity ? 1 : 0.12, anchor: .bottomTrailing)
            .offset(x: phase.isIdentity ? 0 : 36, y: phase.isIdentity ? 0 : 70 + 74 * CGFloat(distance))
            .blur(radius: phase.isIdentity ? 0 : 6)
            .opacity(phase.isIdentity ? 1 : 0)
    }
}
