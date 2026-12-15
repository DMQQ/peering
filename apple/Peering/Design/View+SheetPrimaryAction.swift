import SwiftUI

extension View {
    /// The toolbar action that finishes a sheet. The toolbar already draws the button as glass, so this tints that glass blue instead of painting a second shape inside it. A real `.disabled` turns the tint grey, which hides where to look, so an unavailable action keeps a dimmed blue and simply ignores taps.
    func sheetPrimaryAction(isAvailable: Bool = true) -> some View {
        self
            .buttonStyle(.borderedProminent)
            .tint(ColorPalette.accent.opacity(isAvailable ? 1 : 0.4))
            .allowsHitTesting(isAvailable)
            .accessibilityValue(isAvailable ? "" : String(localized: "Unavailable"))
    }
}
