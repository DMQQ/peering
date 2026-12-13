import SSHCore
import SwiftUI

/// Reached from the terminal toolbar: this screen is about a connection.
/// The footer says tunnels do not survive leaving the app: iOS runs no background daemon for it.
struct SSHForwardsSheet: View {
    let host: SSHHost
    let model: SSHModel

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(host.displayName)
                            .font(.headline)
                        Text(host.detail)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }

                    if host.forwards.isEmpty {
                        Text("This server has no forwards. Add one under the server's own settings, and it opens with the next shell.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Controls.card(String(localized: "Forwards"), footer: String(localized: "A forward runs while this shell does. Closing the shell, or leaving the app for long enough, ends it, and nothing here can run in the background.")) {
                            VStack(spacing: 10) {
                                ForEach(host.forwards) { forward in
                                    row(forward)
                                    if forward.id != host.forwards.last?.id { Controls.divider }
                                }
                            }
                        }
                    }
                }
                .padding(18)
            }
            .background(ColorPalette.backdrop)
            .navigationTitle("Ports")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func row(_ forward: SSHPortForward) -> some View {
        let state = model.forwardState(forward, on: host)

        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(forward.displayName)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(ColorPalette.ink)
                    .lineLimit(1)
                Text(forward.detail)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                // The state on its own line, since it answers the only question the user came with.
                Text(HostWireText.forwardSummary(state))
                    .font(.caption2)
                    .foregroundStyle(tint(state))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Button {
                Task {
                    if state.isRunning {
                        await model.stop(forward, on: host)
                    } else {
                        await model.start(forward, on: host)
                    }
                }
            } label: {
                Text(state.isRunning ? "Stop" : "Start")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(state.isRunning ? ColorPalette.danger : ColorPalette.accent)
                    .frame(minWidth: 52, minHeight: 32)
            }
            .buttonStyle(.plain)
            .disabled(state == .starting)
        }
    }

    private func tint(_ state: SSHForwardState) -> Color {
        switch state {
        case .stopped: return .secondary
        case .starting: return ColorPalette.caution
        case .running(let problem): return problem == nil ? .green : ColorPalette.caution
        case .failed: return ColorPalette.danger
        }
    }
}

#if DEBUG
#Preview("Forwards sheet") {
    SSHForwardsSheet(host: TerminalPreviewData.hosts[0], model: TerminalPreviewData.sshModel())
}
#endif
