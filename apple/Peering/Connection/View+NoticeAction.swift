import SwiftUI

extension View {
    /// The label of an action in a notice on the Connect screen: blue for the one thing to do next, the card's own tone for the rest. Drawn 36 points high and touched at 44.
    func noticeAction(isPrimary: Bool = false) -> some View {
        font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, 16)
            .frame(minHeight: 36)
            .background(isPrimary ? ColorPalette.accent : Color.white.opacity(0.12), in: Capsule())
            .fingerTarget()
    }
}
