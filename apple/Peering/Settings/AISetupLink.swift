import SwiftUI

/// For the person who would rather have an assistant do the Mac half: one tap copies the line that tells it how.
struct AISetupLink: View {
    @State private var copied = false

    var body: some View {
        Button {
            AISetup.copyPrompt()
            copied = true
            Task {
                try? await Task.sleep(for: .seconds(1.6))
                copied = false
            }
        } label: {
            Label(
                copied ? String(localized: "Copied") : String(localized: "Set up with your AI"),
                systemImage: copied ? "checkmark" : "sparkles"
            )
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(ColorPalette.ink)
        .buttonStyle(RailButtonStyle(scale: 0.97))
    }
}
