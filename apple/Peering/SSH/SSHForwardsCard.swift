import SSHCore
import SwiftUI

/// The list lives on the server because a forward to an unsaved machine has no credentials; the shell's screen holds whether any is up.
struct SSHForwardsCard: View {
    @Binding var forwards: [SSHPortForward]

    @State private var isAdding = false
    @State private var editing: SSHPortForward?

    var body: some View {
        Controls.card(String(localized: "Port forwards"), footer: footer) {
            VStack(spacing: 10) {
                if forwards.isEmpty {
                    Text("None. This server opens no ports on this iPhone.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ForEach(forwards) { forward in
                        row(forward)
                        if forward.id != forwards.last?.id { Controls.divider }
                    }
                }

                Controls.divider

                Button {
                    isAdding = true
                } label: {
                    Label("Add a forward", systemImage: "plus")
                        .font(.subheadline.weight(.medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(ColorPalette.accent)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .sheet(isPresented: $isAdding) {
            SSHForwardEditor(existing: forwards, editing: nil) { forward in
                forwards.append(forward)
            } onDelete: { _ in }
            .formSheetBackground()
        }
        .sheet(item: $editing) { forward in
            SSHForwardEditor(existing: forwards, editing: forward) { updated in
                if let index = forwards.firstIndex(where: { $0.id == updated.id }) {
                    forwards[index] = updated
                }
            } onDelete: { removed in
                forwards.removeAll { $0.id == removed.id }
            }
            .formSheetBackground()
        }
    }

    private var footer: String {
        forwards.contains { $0.isEnabled }
            ? String(localized: "These open when a shell on this server does, and close when it ends. Each one listens on this iPhone only, so another app on the phone can reach a service the server can see.")
            : String(localized: "A list of tunnels to set up. Each one listens on this iPhone only, so another app on the phone can reach a service the server can see.")
    }

    private func row(_ forward: SSHPortForward) -> some View {
        HStack(spacing: 10) {
            Button {
                editing = forward
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(forward.displayName)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(forward.isEnabled ? ColorPalette.ink : .secondary)
                        .lineLimit(1)
                    Text(forward.detail)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // The switch is here too: turning one off is common and a sheet would be a form for a boolean.
            Toggle("", isOn: Binding(
                get: { forward.isEnabled },
                set: { isOn in
                    guard let index = forwards.firstIndex(where: { $0.id == forward.id }) else { return }
                    forwards[index].isEnabled = isOn
                }
            ))
            .labelsHidden()
            .tint(ColorPalette.accent)
            .accessibilityLabel("Start \(forward.displayName) with the shell")
        }
    }
}

#if DEBUG
#Preview("Forwards, two listed") {
    @Previewable @State var forwards = TerminalPreviewData.forwards
    SSHForwardsCard(forwards: $forwards)
        .padding(16)
        .background(ColorPalette.backdrop)
}

#Preview("Forwards, none") {
    @Previewable @State var forwards: [SSHPortForward] = []
    SSHForwardsCard(forwards: $forwards)
        .padding(16)
        .background(ColorPalette.backdrop)
}
#endif
