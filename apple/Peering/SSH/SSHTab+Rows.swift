import PeeringKit
import SSHCore
import SwiftUI

extension SSHTab {
    func row(_ host: SSHHost) -> some View {
        HStack(spacing: 10) {
            // Through the gate so a locked server asks first; the gate lives on the model because this row is not the only way in.
            Button {
                model.requestOpen(host)
            } label: {
                HStack(spacing: 12) {
                    IconTile(symbol: "server.rack")

                    VStack(alignment: .leading, spacing: 2) {
                        Text(host.displayName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(ColorPalette.ink)
                            .lineLimit(1)
                        Text(serverDetail(host))
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    // No chevron: these rows do something rather than lead somewhere.
                    Spacer(minLength: 8)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            rowMenu(host)
        }
        .padding(.leading, 10)
        .padding(.trailing, 2)
        .padding(.vertical, 5)
        .rowSurface()
    }

    private func serverDetail(_ host: SSHHost) -> String {
        host.lock.isLocked ? String(localized: "\(host.detail) · Locked") : host.detail
    }

    /// A menu rather than a long press: nothing mentions the gesture, and forgetting a key is needed exactly when the connection has failed.
    private func rowMenu(_ host: SSHHost) -> some View {
        Menu {
            Button("New shell", systemImage: "plus.rectangle.on.rectangle") {
                openAnother(host)
            }
            Button("Edit…", systemImage: "pencil") { editingHost = host }

            // Also here, not only in the editor: the user needs the key line while sitting at the server.
            if case .key = model.storedCredential(for: host) {
                Button("Public key…", systemImage: "doc.on.doc") { showingPublicKey = host }
            }

            if model.hasStoredCredential(for: host) {
                Button("Forget how to sign in", systemImage: "key.slash", role: .destructive) {
                    deletingCredential = host
                }
                .menuDanger()
            }

            if model.isKeyKnown(for: host) {
                // The only route past a changed key; the screen that says the key changed is where users look.
                Button("Forget its key", systemImage: "key.slash", role: .destructive) {
                    model.forgetKey(for: host)
                }
                .menuDanger()
            }

            Button("Delete…", systemImage: "trash", role: .destructive) { deletingHost = host }
                .menuDanger()
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .menuInk()
        .accessibilityLabel("More options for \(host.displayName)")
    }

    func openRow(_ open: SSHTerminal) -> some View {
        // Siblings, not nested: a tap on the close must not also mean "go to this shell".
        HStack(spacing: 10) {
            Button {
                model.selectedTerminalID = open.id
            } label: {
                HStack(spacing: 12) {
                    ZStack(alignment: .bottomTrailing) {
                        IconTile(symbol: "terminal")
                        Circle()
                            .fill(statusTint(open))
                            .frame(width: 9, height: 9)
                            .overlay(Circle().strokeBorder(ColorPalette.backdrop, lineWidth: 1.5))
                            .offset(x: 2, y: 2)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(open.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(ColorPalette.ink)
                            .lineLimit(1)
                        Text(openStatus(open))
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    // No chevron: these rows do something rather than lead somewhere.
                    Spacer(minLength: 8)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                model.requestClose(open)
            } label: {
                // Quiet like the row menu beside it: red is for the prompt that follows, not for a tap that only asks.
                Image(systemName: "xmark.circle")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("End \(open.title)")
        }
        .padding(.leading, 10)
        .padding(.trailing, 2)
        .padding(.vertical, 5)
        .rowSurface()
        .terminalEndPrompt(
            name: open.title,
            detail: String(localized: "The shell on the server stops, along with anything running in it. Your other shells are left alone."),
            isPresented: Binding(
                get: { model.pendingClose?.id == open.id },
                set: { if !$0 { model.pendingClose = nil } }
            ),
            onEnd: {
                model.close(open)
                model.pendingClose = nil
            }
        )
    }

    private func statusTint(_ open: SSHTerminal) -> Color {
        switch open.phase {
        case .connecting: return ColorPalette.caution
        case .live: return .green
        case .ended: return ColorPalette.danger
        }
    }

    private func openStatus(_ open: SSHTerminal) -> String {
        switch open.phase {
        case .connecting: return String(localized: "\(open.host.detail) · Connecting")
        case .live: return String(localized: "\(open.host.detail) · Live")
        case .ended(let reason): return reason ?? String(localized: "\(open.host.detail) · Ended")
        }
    }
}
