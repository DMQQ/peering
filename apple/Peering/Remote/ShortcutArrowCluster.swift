import SwiftUI

/// Escape, Tab, Delete and Return on the left, the arrows on the right: the keys the shortcuts panel adds to what a phone keyboard can send. The caller decides how a key is sent, so a latched modifier can be applied.
struct ShortcutArrowCluster: View {
    let sendKey: (UInt16) -> Void
    let onDelete: () -> Void
    let onEnter: () -> Void

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    panelKey("escape", label: String(localized: "Escape"), caption: "esc", width: 64) { sendKey(53) }
                    panelKey("arrow.right.to.line", label: String(localized: "Tab"), caption: String(localized: "tab"), width: 64) { sendKey(48) }
                }
                HStack(spacing: 6) {
                    panelKey("delete.backward", label: String(localized: "Delete"), caption: String(localized: "delete"), width: 64, action: onDelete)
                    panelKey("return", label: String(localized: "Enter"), caption: String(localized: "return"), width: 64, action: onEnter)
                }
            }
            Spacer(minLength: 0)
            VStack(spacing: 6) {
                panelKey("chevron.up", label: String(localized: "Up arrow")) { sendKey(126) }
                HStack(spacing: 6) {
                    panelKey("chevron.left", label: String(localized: "Left arrow")) { sendKey(123) }
                    panelKey("chevron.down", label: String(localized: "Down arrow")) { sendKey(125) }
                    panelKey("chevron.right", label: String(localized: "Right arrow")) { sendKey(124) }
                }
            }
        }
    }

    private func panelKey(_ icon: String, label: String, caption: String? = nil, width: CGFloat = 52, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Image(systemName: icon).font(.system(size: caption == nil ? 15 : 13, weight: .semibold))
                if let caption { Text(caption).font(.system(size: 9, weight: .medium)).opacity(0.7) }
            }
                .frame(width: width, height: 40)
                .glassSurface(in: RoundedRectangle(cornerRadius: 9, style: .continuous), interactive: true)
                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(RailButtonStyle(scale: 0.86, haptic: true))
        .accessibilityLabel(label)
    }
}

#if DEBUG
#Preview("Escape, tab, delete, return and arrows", traits: .sizeThatFitsLayout) {
    ShortcutArrowCluster(sendKey: { _ in }, onDelete: {}, onEnter: {})
        .padding()
        .frame(width: 360)
        .background(ColorPalette.backdrop)
}
#endif
