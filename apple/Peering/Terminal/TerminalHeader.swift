import SwiftUI

/// The one row over a terminal: the way back, the shells by name, and ending the one on screen. It stands in for the navigation bar, whose title only repeated the selected tab.
struct TerminalHeader<Tabs: View>: View {
    let back: () -> Void
    /// Absent where there is no shell left to end.
    var end: (() -> Void)?
    @ViewBuilder let tabs: () -> Tabs

    var body: some View {
        HStack(spacing: 0) {
            button("chevron.left", label: String(localized: "Back"), action: back)
            tabs()
                .frame(maxWidth: .infinity)
            if let end {
                button("xmark", label: String(localized: "End"), tint: ColorPalette.danger, action: end)
            }
        }
        .padding(.horizontal, ChromeMetrics.edgeInset)
    }

    private func button(_ symbol: String, label: String, tint: Color = ColorPalette.ink, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 40, height: 40)
                .glassSurface(in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(RailButtonStyle(scale: 0.85, haptic: true))
        .accessibilityLabel(label)
    }
}
