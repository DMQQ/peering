import SSHCore
import SwiftUI

/// Drawn as a Mac's card is: its picture, its name, then what can be done with it.
struct SSHServerCard<Menu: View>: View {
    let host: SSHHost
    let preview: [String]
    /// The server's running shell, which a tap on the card returns to.
    let shell: SSHTerminal?
    /// Told where the card sits, for the screen that opens out of it.
    let open: (CGRect) -> Void
    let openPanel: (SSHShellPanel) -> Void
    @ViewBuilder let menu: () -> Menu

    @State private var frame = CGRect.zero

    var body: some View {
        ZStack(alignment: .bottom) {
            ZStack(alignment: .topTrailing) {
                Button { open(frame) } label: { face }
                    .buttonStyle(RailButtonStyle(scale: 0.98))
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
                menu()
                    .padding(16)
            }
            HStack(spacing: 8) {
                shortcut(String(localized: "Shell"), systemImage: "terminal") { open(frame) }
                shortcut(String(localized: "Files"), systemImage: "folder") { openPanel(.files) }
                shortcut(String(localized: "Ports"), systemImage: "point.3.connected.trianglepath.dotted") { openPanel(.ports) }
            }
            .padding(10)
        }
    }

    private var face: some View {
        VStack(alignment: .leading, spacing: 12) {
            SSHTerminalPicture(lines: preview, isLocked: host.lock.isLocked)
            VStack(alignment: .leading, spacing: 2) {
                Text(host.displayName)
                    .font(DisplayFont.display(.title2))
                    .foregroundStyle(ColorPalette.ink)
                    .lineLimit(2)
                HStack(spacing: 7) {
                    Circle()
                        .fill(statusTint)
                        .frame(width: 8, height: 8)
                    Text(host.detail)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if let status {
                    Label(status, systemImage: shell?.phase.isOver == true ? "exclamationmark.triangle.fill" : "arrow.turn.down.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(fill, in: Capsule())
                        .padding(.top, 8)
                }
            }
            .padding(.horizontal, 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .padding(.bottom, 56)
        // A card with something running is filled with its state, not just labelled with it.
        .background(shell == nil ? Color.white.opacity(0.07) : fill.opacity(0.28), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var fill: Color {
        shell?.phase.isOver == true ? ColorPalette.danger : ColorPalette.accent
    }

    private var statusTint: Color {
        switch shell?.phase {
        case .connecting: ColorPalette.caution
        case .live: .green
        case .ended: ColorPalette.danger
        case nil: Color.white.opacity(0.3)
        }
    }

    private var status: String? {
        switch shell?.phase {
        case .connecting: String(localized: "Connecting…")
        case .live: String(localized: "Open · tap to return")
        case .ended: String(localized: "Ended · tap to look")
        case nil: nil
        }
    }

    private func shortcut(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .glassButton(height: 44)
        }
        .buttonStyle(RailButtonStyle(scale: 0.96))
    }
}

private extension SSHTerminal.Phase {
    var isOver: Bool {
        if case .ended = self { return true }
        return false
    }
}
