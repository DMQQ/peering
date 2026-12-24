import SwiftUI

/// A settings row that is one button from edge to edge, and lights up under the finger so it reads as one.
struct SettingsRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(configuration.isPressed ? 0.1 : 0))
                    .padding(.horizontal, -8)
            }
            .animation(.highlight(configuration.isPressed), value: configuration.isPressed)
    }
}
