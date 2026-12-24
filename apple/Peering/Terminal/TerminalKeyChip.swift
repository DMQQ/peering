import SwiftUI

/// One chip, written (`esc`, `⌃C`) in the notation a shell prints. Its own view because the file browser shows three of these keys while the deck is away.
struct TerminalKeyChip: View {
    let title: String
    let label: String
    var height: CGFloat = 40
    var flexible: Bool = false
    /// A fixed width, for a key that should leave the room to its neighbours.
    var width: CGFloat?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .medium, design: .monospaced))
                .foregroundStyle(ColorPalette.ink)
                .lineLimit(1)
                .padding(.horizontal, flexible || width != nil ? 2 : 9)
                .frame(minWidth: flexible || width != nil ? nil : 46, maxWidth: flexible ? .infinity : nil)
                .frame(width: width)
                .frame(height: height)
                .terminalKeyBackground(cornerRadius: 7)
        }
        .buttonStyle(RailButtonStyle(scale: 0.88))
        .accessibilityLabel(label)
    }
}

private extension View {
    func terminalKeyBackground(cornerRadius: CGFloat) -> some View {
        glassSurface(in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

#if DEBUG
#Preview("Key chips", traits: .sizeThatFitsLayout) {
    HStack(spacing: 6) {
        TerminalKeyChip(title: "esc", label: "Escape") {}
        TerminalKeyChip(title: "⌃C", label: "Interrupt") {}
    }
    .padding(12)
    .background(ColorPalette.backdrop)
}
#endif
