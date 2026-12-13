import PeeringKit
import SSHCore
import SwiftUI

/// Everything a shell can be told without typing: the keys used all the time in one row, and under it the quick commands with a button for all the rest.
/// Shared by both terminals: these escape sequences are read by the shell, which reads the same bytes on a Mac or a server.
struct TerminalDeck: View {
    let commands: [SSHQuickCommand]
    let run: (SSHQuickCommand) -> Void
    let remove: (SSHQuickCommand) -> Void
    let edit: () -> Void

    let send: (String) -> Void
    var isEnabled = true

    @State private var showsAllKeys = false
    @AppStorage(PreferenceKeys.terminalTextSize) private var textSize = TerminalMetrics.TextSize.regular.rawValue

    var body: some View {
        mainRow
            .background(ColorPalette.backdrop)
            .overlay(alignment: .top) { hairline }
            .disabled(!isEnabled)
            .sheet(isPresented: $showsAllKeys) {
                TerminalAllKeys(
                    commands: commands,
                    run: run,
                    remove: remove,
                    edit: edit,
                    send: send
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(ColorPalette.backdrop)
            }
    }

    // MARK: - Fixed row

    /// One row: the three keys used all the time, the four arrows as one joined group, and a button for everything else. Enter is the send button of the input.
    private var mainRow: some View {
        HStack(spacing: 6) {
            Button { showsAllKeys = true } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(ColorPalette.ink)
                    .frame(width: 36, height: 44)
                    .terminalKeyBackground(cornerRadius: 9)
            }
            .buttonStyle(RailButtonStyle(scale: 0.9))
            .accessibilityLabel("More keys and quick commands")

            narrowKey("esc", label: String(localized: "Escape"), bytes: "\u{1B}")
            narrowKey("tab", label: String(localized: "Tab"), bytes: "\t")
            narrowKey("⌃C", label: String(localized: "Interrupt"), bytes: "\u{03}")

            HStack(spacing: 0) {
                arrow("←", label: String(localized: "Left"), bytes: "\u{1B}[D")
                arrow("↑", label: String(localized: "Up"), bytes: "\u{1B}[A")
                arrow("↓", label: String(localized: "Down"), bytes: "\u{1B}[B")
                arrow("→", label: String(localized: "Right"), bytes: "\u{1B}[C")
            }
            .terminalKeyBackground(cornerRadius: 9)
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    private func arrow(_ title: String, label: String, bytes: String) -> some View {
        Button { send(bytes) } label: {
            Text(title)
                .font(.system(size: 21, weight: .medium))
                .foregroundStyle(ColorPalette.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .overlay(alignment: .trailing) {
                    if title != "→" { Rectangle().fill(.white.opacity(0.12)).frame(width: 0.5, height: 20) }
                }
        }
        .buttonStyle(RailButtonStyle(scale: 0.92))
        .accessibilityLabel(label)
    }

    // MARK: - Helpers

    private func key(_ title: String, label: String, bytes: String) -> some View {
        TerminalKeyChip(title: title, label: label) { send(bytes) }
    }

    private func narrowKey(_ title: String, label: String, bytes: String) -> some View {
        TerminalKeyChip(title: title, label: label, height: 44, width: 38) { send(bytes) }
    }

    private func flexKey(_ title: String, label: String, bytes: String) -> some View {
        TerminalKeyChip(title: title, label: label, flexible: true) { send(bytes) }
    }

    private var hairline: some View {
        Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
    }
}

/// One chip, written (`esc`, `⌃C`) in the notation a shell prints. Its own view because the file browser shows three of these keys while the deck is away.
struct TerminalKeyChip: View {
    let title: String
    let label: String
    var height: CGFloat = 40
    var flexible: Bool = false
    /// A fixed width, for a key that should leave the room to its neighbours.
    var width: CGFloat?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .medium, design: .monospaced))
                .foregroundStyle(ColorPalette.ink)
                .lineLimit(1)
                .padding(.horizontal, flexible || width != nil ? 2 : 9)
                .frame(minWidth: flexible || width != nil ? nil : 46, maxWidth: flexible ? .infinity : nil)
                .frame(width: width)
                .frame(height: height)
                .terminalKeyBackground(cornerRadius: 7)
        }
        .buttonStyle(RailButtonStyle(scale: 0.88))
        .accessibilityLabel(label)
    }
}

private extension View {
    func terminalKeyBackground(cornerRadius: CGFloat) -> some View {
        glassSurface(in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

#if DEBUG
#Preview("Deck, with quick commands") {
    TerminalDeck(
        commands: TerminalPreviewData.commands,
        run: { _ in },
        remove: { _ in },
        edit: {},
        send: { _ in }
    )
    .padding(.top, 120)
    .background(ColorPalette.backdrop)
}

#Preview("Deck, nothing saved yet") {
    TerminalDeck(commands: [], run: { _ in }, remove: { _ in }, edit: {}, send: { _ in })
        .padding(.top, 120)
        .background(ColorPalette.backdrop)
}

#Preview("Deck, disabled while the shell is not ready") {
    TerminalDeck(
        commands: TerminalPreviewData.commands,
        run: { _ in },
        remove: { _ in },
        edit: {},
        send: { _ in },
        isEnabled: false
    )
    .padding(.top, 120)
    .background(ColorPalette.backdrop)
}

#Preview("Key chips", traits: .sizeThatFitsLayout) {
    HStack(spacing: 6) {
        TerminalKeyChip(title: "esc", label: "Escape") {}
        TerminalKeyChip(title: "⌃C", label: "Interrupt") {}
        TerminalKeyChip(title: "⌥←", label: "Word left", flexible: true) {}
        TerminalKeyChip(title: "pg↓", label: "Page down", width: 38) {}
    }
    .padding(12)
    .background(ColorPalette.backdrop)
}
#endif
