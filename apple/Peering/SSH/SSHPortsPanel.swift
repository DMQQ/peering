import SSHCore
import SwiftUI

/// The dock's pull-up panel of this server's forwards.
struct SSHPortsPanel: View {
    let hostID: SSHHost.ID
    /// Used when the server has been deleted while its shell is still open.
    let fallback: SSHHost
    let model: SSHModel

    @State private var isAdding = false

    private var host: SSHHost { model.hosts.first { $0.id == hostID } ?? fallback }

    var body: some View {
        ScrollView {
                VStack(spacing: 12) {
                    Text("Open this iPhone's Safari on a service the server can see.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    ForEach(host.forwards) { row($0) }

                    Button { isAdding = true } label: {
                        Label("Add a forward", systemImage: "plus")
                            .glassButton()
                    }
                    .buttonStyle(RailButtonStyle(scale: 0.98))

                    Text("A forward runs while this shell does. Closing the shell, or leaving the app for long enough, ends it, and nothing here can run in the background.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(18)
        }
        .sheet(isPresented: $isAdding) {
            SSHForwardEditor(existing: host.forwards, editing: nil) { forward in
                var updated = host
                updated.forwards.append(forward)
                model.save(updated)
                Task { await model.start(forward, on: updated) }
            } onDelete: { _ in }
            .formSheetBackground()
        }
    }

    private func row(_ forward: SSHPortForward) -> some View {
        let state = model.forwardState(forward, on: host)

        return HStack(spacing: 12) {
            Circle()
                .fill(state == .stopped ? Color.white.opacity(0.18) : tint(state))
                .frame(width: 9, height: 9)
            VStack(alignment: .leading, spacing: 3) {
                Text(forward.displayName)
                    .font(DisplayFont.display(.headline))
                    .foregroundStyle(ColorPalette.ink)
                    .lineLimit(1)
                Text(forward.detail)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                // The state on its own line, since it answers the only question the user came with.
                Text(HostWireText.forwardSummary(state))
                    .font(.caption)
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
                    .glassButton(tint: state.isRunning ? nil : ColorPalette.accent, height: 36)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(RailButtonStyle(scale: 0.96))
            .disabled(state == .starting)
        }
        .padding(14)
        .cardBackground()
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
#Preview("Ports panel") {
    SSHPortsPanel(
        hostID: TerminalPreviewData.hosts[0].id,
        fallback: TerminalPreviewData.hosts[0],
        model: TerminalPreviewData.sshModel()
    )
}
#endif
