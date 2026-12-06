import SwiftUI

/// One view for both terminals, at the end of the command capsule while the keyboard is up.
struct TerminalHideKeyboardKey: View {
    var body: some View {
        Button {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        } label: {
            Image(systemName: "keyboard.chevron.compact.down")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Hide keyboard")
        .transition(.opacity.combined(with: .scale(scale: 0.8)))
    }
}
