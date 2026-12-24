import SwiftUI

/// The round close button in the corner of the app's short glass sheets.
struct SheetCloseButton: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button { dismiss() } label: {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(ColorPalette.onGlassSecondary)
                .frame(width: 30, height: 30)
                .background(.quaternary, in: Circle())
                .fingerTarget()
        }
        .buttonStyle(.plain)
        .padding(16)
        .accessibilityLabel(String(localized: "Close"))
    }
}

#if DEBUG
#Preview("Close", traits: .sizeThatFitsLayout) {
    SheetCloseButton()
        .background(ColorPalette.backdrop)
}
#endif
