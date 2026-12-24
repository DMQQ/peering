import SwiftUI

/// The row under a file browser, shared by both browsers: everything they differ by is a closure. The switch back to the shell is the dock's Files button.
struct FileBrowseBar: View {
    let isEnabled: Bool
    var showsKeys = true

    var onInterrupt: () -> Void
    var onEscape: () -> Void
    var onTab: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            // The three keys worth having while the key strip is away: Ctrl-C first, because a command flooding output does not stop for folders, then esc and tab.
            if showsKeys {
                TerminalKeyChip(title: "⌃C", label: String(localized: "Interrupt"), height: 30, action: onInterrupt)
                TerminalKeyChip(title: "esc", label: String(localized: "Escape"), height: 30, action: onEscape)
                TerminalKeyChip(title: "tab", label: String(localized: "Tab"), height: 30, action: onTab)

                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(ColorPalette.backdrop)
        .overlay(alignment: .top) { hairline }
        .disabled(!isEnabled)
    }

    private var hairline: some View {
        Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
    }
}

#if DEBUG
#Preview("Key bar") {
    FileBrowseBar(isEnabled: true, onInterrupt: {}, onEscape: {}, onTab: {})
        .darkPreviewCanvas()
}
#endif
