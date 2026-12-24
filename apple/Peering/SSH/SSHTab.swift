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

                    section(String(localized: "Your servers"), systemImage: "server.rack") {
                        if listedHosts.isEmpty {
                            emptyCard
                        } else {
                            ForEach(listedHosts) { host in
                                row(host)
                            }
                        }
                    }
                    .tourAnchor(.serversList)
                }
                .adaptiveContentColumn()
                .padding(18)
            }
        }
        .navigationTitle(String(localized: "Servers"))
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            if !model.hosts.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { isAdding = true } label: {
                        Image(systemName: "plus")
                            .foregroundStyle(ColorPalette.ink)
                    }
                    .accessibilityLabel("Add a server")
                }
            }
        }
        .firstRunTours(dueServerTours) { $0.markSeen() }
    }

    /// The saved servers, and any deleted while its shell still runs, so that shell is never out of reach.
    private var listedHosts: [SSHHost] {
        var listed = model.hosts
        for open in model.openShells where !listed.contains(where: { $0.id == open.host.id }) {
            listed.append(open.host)
        }
        return listed
    }

    private var dueServerTours: [Tour] {
        hasSeenTourServers ? [] : [.servers]
    }

    /// The only add button while there is nothing saved; with servers listed it is the one in the bar.
    private var emptyCard: some View {
        VStack(spacing: 14) {
            SSHTerminalPicture(lines: ["$ ssh you@your-server"])
            Text("Your servers, one tap away")
                .font(DisplayFont.display(.title2))
                .foregroundStyle(ColorPalette.ink)
                .multilineTextAlignment(.center)
                .padding(.top, 8)
            Text("A Linux box, a Raspberry Pi, a cloud server. Add it once and a tap opens a shell on it.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button { isAdding = true } label: {
                Label("Add a server", systemImage: "plus")
                    .glassButton(tint: ColorPalette.accent)
            }
            .buttonStyle(RailButtonStyle(scale: 0.98))
            .tourAnchor(.serversAdd)
        }
        .frame(maxWidth: .infinity)
        .padding(14)
        .cardBackground()
    }

    private func section<Content: View>(
        _ title: String,
        systemImage: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Controls.sectionLabel(title, systemImage: systemImage)
            content()
        }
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
