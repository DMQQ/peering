import PeeringKit
import SSHCore
import SwiftUI

/// Every key the deck leaves out, grouped by what it does and named in words, since `⌃K` on its own says little.
struct TerminalAllKeys: View {
    let commands: [SSHQuickCommand]
    let run: (SSHQuickCommand) -> Void
    let remove: (SSHQuickCommand) -> Void
    let edit: () -> Void
    let send: (String) -> Void
    let close: () -> Void
    @AppStorage(PreferenceKeys.terminalTextSize) private var textSize = TerminalMetrics.TextSize.regular.rawValue

    private struct Group: Identifiable {
        let id: String
        let title: LocalizedStringKey
        let keys: [(title: String, label: String, bytes: String)]
    }

    private var groups: [Group] {
        [
            Group(id: "move", title: "Move the cursor", keys: [
                ("⌥←", String(localized: "Word left"), "\u{1B}b"),
                ("⌥→", String(localized: "Word right"), "\u{1B}f"),
                ("⌃A", String(localized: "Start of line"), "\u{01}"),
                ("⌃E", String(localized: "End of line"), "\u{05}")
            ]),
            Group(id: "delete", title: "Delete", keys: [
                ("⌫", String(localized: "Backspace"), "\u{7F}"),
                ("del", String(localized: "Delete forward"), "\u{1B}[3~"),
                ("⌃W", String(localized: "Delete word before"), "\u{17}"),
                ("⌃U", String(localized: "Delete to start of line"), "\u{15}"),
                ("⌃K", String(localized: "Delete to end of line"), "\u{0B}")
            ]),
            Group(id: "session", title: "Shell and programs", keys: [
                ("⌃D", String(localized: "End of input"), "\u{04}"),
                ("⌃Z", String(localized: "Suspend"), "\u{1A}"),
                ("⌃L", String(localized: "Clear screen"), "\u{0C}"),
                ("⌃R", String(localized: "Search history"), "\u{12}"),
                ("⇧tab", String(localized: "Back tab"), "\u{1B}[Z")
            ]),
            Group(id: "page", title: "Pages and ends", keys: [
                ("home", String(localized: "Home"), "\u{1B}[H"),
                ("end", String(localized: "End"), "\u{1B}[F"),
                ("pg↑", String(localized: "Page up"), "\u{1B}[5~"),
                ("pg↓", String(localized: "Page down"), "\u{1B}[6~"),
                ("ins", String(localized: "Insert"), "\u{1B}[2~")
            ])
        ]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                quickCommands
                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(group.title)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], spacing: 8) {
                            ForEach(group.keys, id: \.title) { key in
                                Button { send(key.bytes) } label: {
                                    HStack(spacing: 10) {
                                        Text(key.title)
                                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                                            .foregroundStyle(ColorPalette.ink)
                                            .frame(minWidth: 40)
                                            .padding(.vertical, 6)
                                            .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                        Text(key.label)
                                            .font(.footnote)
                                            .foregroundStyle(.white.opacity(0.75))
                                            .lineLimit(2)
                                            .multilineTextAlignment(.leading)
                                        Spacer(minLength: 0)
                                    }
                                    .padding(8)
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(.white.opacity(0.14))
                                    }
                                    .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .buttonStyle(RailButtonStyle(scale: 0.96))
                                .accessibilityLabel(key.label)
                            }
                        }
                    }
                }
            }
            .padding(16)
            textSizeRow
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
        }
    }

    private var quickCommands: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Quick commands")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], spacing: 8) {
                ForEach(commands) { command in
                    Button {
                        close()
                        run(command)
                    } label: {
                        Text(command.displayTitle)
                            .font(.system(size: 13, weight: .medium, design: .monospaced))
                            .foregroundStyle(ColorPalette.ink)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                            .overlay {
                                RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.14))
                            }
                            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(RailButtonStyle(scale: 0.95))
                    .contextMenu {
                        Button("Delete", systemImage: "trash", role: .destructive) { remove(command) }
                            .menuDanger()
                    }
                }
                // Drawn even when nothing is saved, so the feature is discoverable.
                Button {
                    close()
                    edit()
                } label: {
                    Label(commands.isEmpty ? "Add" : "Edit", systemImage: commands.isEmpty ? "plus" : "slider.horizontal.3")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(ColorPalette.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .overlay {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(.white.opacity(0.14), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(RailButtonStyle(scale: 0.95))
            }
        }
    }

    private var textSizeRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Text size")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            Picker("Terminal text size", selection: $textSize) {
                ForEach(TerminalMetrics.TextSize.allCases) { size in
                    Text(size.name).tag(size.rawValue)
                }
            }
            .pickerStyle(.segmented)
        }
    }
}

#if DEBUG
#Preview("All keys, with quick commands") {
    TerminalAllKeys(
        commands: TerminalPreviewData.commands,
        run: { _ in },
        remove: { _ in },
        edit: {},
        send: { _ in },
        close: {}
    )
    .background(ColorPalette.backdrop)
}

#Preview("All keys, nothing saved yet") {
    TerminalAllKeys(commands: [], run: { _ in }, remove: { _ in }, edit: {}, send: { _ in }, close: {})
        .background(ColorPalette.backdrop)
}
#endif
