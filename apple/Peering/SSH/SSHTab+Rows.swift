import PeeringKit
import SSHCore
import SwiftUI

extension SSHTab {
    func row(_ host: SSHHost) -> some View {
        let shells = model.openShells.filter { $0.host.id == host.id }
        return SSHServerCard(
            host: host,
            preview: model.preview(of: host),
            shell: shells.first,
            open: { frame in
                model.cardOrigin = frame
                model.requestOpen(host)
            },
            openPanel: { model.requestOpen(host, showing: $0) },
            menu: { rowMenu(host, shells: shells) }
        )
        .terminalEndPrompt(
            name: model.pendingClose?.title ?? "",
            detail: String(localized: "The shell on the server stops, along with anything running in it. Your other shells are left alone."),
            isPresented: Binding(
                get: { model.pendingClose?.host.id == host.id },
                set: { if !$0 { model.pendingClose = nil } }
            ),
            onEnd: {
                if let open = model.pendingClose { model.close(open) }
                model.pendingClose = nil
            }
        )
    }

    /// A menu rather than a long press: nothing mentions the gesture, and forgetting a key is needed exactly when the connection has failed.
    private func rowMenu(_ host: SSHHost, shells: [SSHTerminal]) -> some View {
        Menu {
            ForEach(shells) { open in
                Button("End \(open.title)", systemImage: "xmark.circle", role: .destructive) { model.requestClose(open) }
                    .menuDanger()
            }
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
            CardMenuLabel()
        }
        .menuInk()
        .accessibilityLabel("More options for \(host.displayName)")
    }
}
