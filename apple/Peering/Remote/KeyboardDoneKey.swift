import SwiftUI
import UIKit

/// A word on a blue pill, unlike every key beside it: the keyboard glyph alone did not read as the way to close.
struct KeyboardDoneKey: View {
    let close: () -> Void

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            close()
        } label: {
            Label("Done", systemImage: "chevron.down")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(height: StripKey.height)
                .background(ColorPalette.accent, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(RailButtonStyle(scale: 0.92))
        .accessibilityLabel(String(localized: "Hide keyboard"))
    }
}
