import SwiftUI

/// The one action that finishes a sheet (Save, Commit, Send back): blue so the eye lands on it, and the same blue dimmed while the form cannot be submitted, where the system's own disabled prominent button turns grey and tells nobody where to look.
struct SheetPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white.opacity(isEnabled ? 1 : 0.55))
            .padding(.horizontal, 16)
            .frame(minHeight: 36)
            .background(ColorPalette.accent.opacity(isEnabled ? 1 : 0.4), in: Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(Motion.tap, value: isEnabled)
    }
}

extension ButtonStyle where Self == SheetPrimaryButtonStyle {
    static var sheetPrimary: SheetPrimaryButtonStyle { SheetPrimaryButtonStyle() }
}
