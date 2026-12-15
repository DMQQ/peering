import PeeringKit
import SSHCore
import SwiftUI

/// The Servers tab: the machines saved by hand, and whichever shell is open.
struct SSHTab: View {
    /// Owned by the app: an intent must be able to open a shell before this screen is built.
    @Environment(SSHModel.self) var model

    @Environment(SessionModel.self) private var session

    @AppStorage(PreferenceKeys.hasSeenTourServers) private var hasSeenTourServers = false

    @State private var isAdding = false
    @State var editingHost: SSHHost?
    @State var showingPublicKey: SSHHost?
    @State var deletingCredential: SSHHost?
    @State var deletingHost: SSHHost?
    @State var password = ""
    @State var rememberPassword = true

    /// Held on the model: the request can come from Siri as easily as from a tap.
    private var isAskingForPassword: Binding<Bool> {
        Binding(
            get: { model.pendingPasswordHost != nil },
            set: { if !$0 { model.pendingPasswordHost = nil } }
        )
    }

    /// Held on the model: the request can arrive from a Shortcut.
    private var isLocked: Binding<Bool> {
        Binding(
            get: { model.lockedHost != nil },
            set: { if !$0 { model.cancelUnlock() } }
        )
    }

    var body: some View {
        NavigationStack {
            if let terminal = model.selectedTerminal {
                SSHTerminalScreen(model: model, terminal: terminal) { editingHost = $0 }
            } else {
                servers
            }
        }
        .tint(ColorPalette.accent)
        .sheet(isPresented: $isAdding) {
            SSHHostEditor(existing: nil, credential: nil, hasStoredPasscode: false) { host, secrets in
                model.save(host, passcode: secrets.passcode)
                model.apply(secrets.credential, to: host, rememberPassword: secrets.rememberPassword)
            }
            .formSheetBackground()
        }
        .sheet(item: $editingHost) { host in
            SSHHostEditor(
                existing: host,
                credential: model.storedCredential(for: host),
                hasStoredPasscode: model.hasPasscode(for: host)
            ) { updated, secrets in
                model.save(updated, passcode: secrets.passcode)
                model.apply(secrets.credential, to: updated, rememberPassword: secrets.rememberPassword)
            }
            .formSheetBackground()
        }
        .sheet(item: $showingPublicKey) { host in
            if case .key(let key) = model.storedCredential(for: host) {
                SSHPublicKeySheet(host: host, key: key)
                    .formSheetBackground()
            }
        }
        .forgetCredentialPrompt(
            host: deletingCredential,
            isPresented: Binding(
                get: { deletingCredential != nil },
                set: { if !$0 { deletingCredential = nil } }
            ),
            onForget: {
                if let host = deletingCredential { model.forgetCredential(for: host) }
                deletingCredential = nil
            }
        )
        .deleteServerPrompt(
            host: deletingHost,
            isPresented: Binding(
                get: { deletingHost != nil },
                set: { if !$0 { deletingHost = nil } }
            ),
            onDelete: {
                if let host = deletingHost { model.delete(host) }
                deletingHost = nil
            }
        )
        .sheet(isPresented: isAskingForPassword) {
            if let host = model.pendingPasswordHost {
                passwordSheet(for: host)
                    .formSheetBackground()
            }
        }
        .sheet(isPresented: isLocked) {
            if let host = model.lockedHost {
                SSHLockSheet(host: host)
                    .formSheetBackground()
            }
        }
        .sheet(isPresented: hasKeyPrompt) {
            if let prompt = model.keyPrompt {
                keyPromptSheet(prompt)
                    .formSheetBackground()
            }
        }
    }

    private var hasKeyPrompt: Binding<Bool> {
        Binding(
            get: { model.keyPrompt != nil },
            set: { if !$0 { model.answerKeyPrompt(false) } }
        )
    }

    // MARK: - The list

    private var servers: some View {
        ZStack {
            AppBackdrop()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {

                    // A shell keeps running while the list is up, so the list must offer a way back to it.
                    if !model.openShells.isEmpty {
                        card(String(localized: "Open"), systemImage: "terminal") {
                            // `openShells`, not every terminal: a failed connection has no session to return to.
                            ForEach(model.openShells) { open in
                                openRow(open)
                            }
                        }
                        // An absent control reports no frame, and the tour drops a step with no frame.
                        .tourAnchor(.serversOpen)
                    }

                    card(String(localized: "Servers"), systemImage: "server.rack") {
                        if model.hosts.isEmpty {
                            emptyRow
                        } else {
                            ForEach(model.hosts) { host in
                                row(host)
                            }
                        }
                    }
                    .tourAnchor(.serversList)

                    Button {
                        isAdding = true
                    } label: {
                        Label("Add a server", systemImage: "plus")
                            .primaryCapsule()
                    }
                    .buttonStyle(.plain)
                    .tourAnchor(.serversAdd)
                }
                .adaptiveContentColumn()
                .padding(18)
            }
        }
        .navigationTitle(String(localized: "Servers"))
        .navigationBarTitleDisplayMode(.large)
        .firstRunTours(dueServerTours) { $0.markSeen() }
    }

    private var dueServerTours: [Tour] {
        hasSeenTourServers ? [] : [.servers]
    }

    private var emptyRow: some View {
        HStack(spacing: 12) {
            IconTile(symbol: "server.rack")
            Text("Any machine you reach over SSH: a Linux box, a Raspberry Pi, a cloud server. Add one and a tap opens a shell on it.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .rowSurface()
    }

    private func card<Content: View>(
        _ title: String,
        systemImage: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Controls.sectionLabel(title, systemImage: systemImage)
            VStack(spacing: 8) {
                content()
            }
        }
        .cardSurface()
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#if DEBUG
#Preview("Servers, two saved") {
    SSHTab()
        .environment(TerminalPreviewData.sshModel(hosts: Array(TerminalPreviewData.hosts.prefix(2))))
        .previewEnvironment(.macsNearby)
}

#Preview("Servers, none saved") {
    SSHTab()
        .environment(TerminalPreviewData.sshModel(hosts: []))
        .previewEnvironment(.macsNearby)
}
#endif
