import SwiftUI
import UIKit

/// A chevron on a blue disc, unlike every key beside it: the keyboard glyph alone did not read as the way to close. It stands outside the row that scrolls, so it is always in reach.
struct KeyboardDoneKey: View {
    let close: () -> Void

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            close()
        } label: {
            Image(systemName: "chevron.down")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: StripKey.height, height: StripKey.height)
                .background(ColorPalette.accent, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(RailButtonStyle(scale: 0.92))
        .accessibilityLabel(String(localized: "Hide keyboard"))
    }
}
