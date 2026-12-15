import SSHCore
import SwiftUI

/// One screen for add and edit: separate screens drift.
struct SSHHostEditor: View {
    /// Two cases rather than a `usesKey: Bool`, so a third way in is a case the compiler finds every use of.
    enum Method: Hashable { case password, key }

    let existing: SSHHost?
    /// Passed in because the store is the model's; the editor only needs to word the button and know whether a server may ask for a passcode not yet set.
    let hasStoredPasscode: Bool
    let onSave: (SSHHost, SSHHostSecrets) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var hostname: String
    @State private var port: String
    @State private var username: String
    @State private var method: Method
    @State private var password = ""
    @State private var rememberPassword = true
    @State private var key: SSHKeyPair?
    /// A key already there and left alone is not re-saved: a keychain write per port edit could drop a key replaced elsewhere.
    @State private var keyIsNew = false
    @State private var isChoosingKey = false
    @State private var hasCopiedKey = false
    @State private var lock: SSHHostLock
    @State private var forwards: [SSHPortForward]
    @State private var chosenPasscode: String?
    @State private var isChoosingPasscode = false

    init(
        existing: SSHHost?,
        credential: SSHCredential?,
        hasStoredPasscode: Bool,
        onSave: @escaping (SSHHost, SSHHostSecrets) -> Void
    ) {
        self.existing = existing
        self.hasStoredPasscode = hasStoredPasscode
        self.onSave = onSave
        _name = State(initialValue: existing?.name ?? "")
        _hostname = State(initialValue: existing?.hostname ?? "")
        _port = State(initialValue: existing.map { String($0.port) } ?? "22")
        _username = State(initialValue: existing?.username ?? "")
        _lock = State(initialValue: existing?.lock ?? .off)
        _forwards = State(initialValue: existing?.forwards ?? [])
        // A host with a key opens on the key half, so "why is this not asking for a password" is visible without a tap.
        if case .key(let stored) = credential {
            _method = State(initialValue: .key)
            _key = State(initialValue: stored)
        } else {
            _method = State(initialValue: .password)
        }
    }

    private var portNumber: Int? { SSHHostDraft.port(port) }

    private var hasPasscode: Bool {
        chosenPasscode != nil || hasStoredPasscode
    }

    private var problem: SSHHostDraftProblem? {
        SSHHostDraft.problem(
            hostname: hostname,
            username: username,
            port: port,
            // A server asking for a passcode nobody has set has no way in, so it must not be saveable.
            needsPasscode: lock == .passcode && !hasPasscode,
            // Same for the key half, except a key removed this visit, or Remove would leave Save dead.
            needsKey: method == .key && key == nil && !keyIsNew
        )
    }

    private var canSave: Bool { problem == nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // The port is spelled out because the default is otherwise invisible: a box reached on 2222 that silently says 22 fails with nothing to explain it.
                    Controls.card(String(localized: "Server"),
                        footer: String(localized: "Name is what the tab is called; leave it empty and the host is used. The port is 22 unless your server says otherwise.")
                    ) {
                        VStack(spacing: 10) {
                            field(String(localized: "Name"), systemImage: "tag", text: $name, hint: String(localized: "Optional"))
                            Controls.divider
                            field(String(localized: "Host"), systemImage: "network", text: $hostname, hint: "box.example.com")
                            Controls.divider
                            field(String(localized: "Port"), systemImage: "number", text: $port, hint: "22", keyboard: .numberPad)
                            Controls.divider
                            field(String(localized: "User"), systemImage: "person", text: $username, hint: "root")
                        }
                    }

                    Controls.card(String(localized: "Lock"), footer: lockFooter) {
                        VStack(spacing: 10) {
                            Controls.picker(String(localized: "Ask for"), systemImage: "lock", selection: $lock) {
                                Text("Nothing").tag(SSHHostLock.off)
                                Text("Passcode").tag(SSHHostLock.passcode)
                                // Offered only where it can be answered: without a passcode or biometry `deviceOwnerAuthentication` cannot be evaluated and the server could never be opened.
                                if DeviceAuthentication.canLockServers || lock == .biometrics {
                                    Text(DeviceAuthentication.biometryName).tag(SSHHostLock.biometrics)
                                }
                            }

                            if lock == .passcode {
                                Controls.divider
                                Controls.row(String(localized: "Passcode"), systemImage: "circle.grid.3x3") {
                                    Button(hasPasscode ? "Change" : "Set") { isChoosingPasscode = true }
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(ColorPalette.accent)
                                }
                            }
                        }
                    }

                    Controls.card(String(localized: "Sign in with"), footer: signInFooter) {
                        VStack(spacing: 10) {
                            Controls.picker(String(localized: "Using"), systemImage: "person.badge.key", selection: $method) {
                                Text("Password").tag(Method.password)
                                Text("Key").tag(Method.key)
                            }

                            switch method {
                            case .password:
                                Controls.divider
                                HStack(spacing: 11) {
                                    Controls.icon("key")
                                    // Shown rather than dotted: hiding a password the user is checking against the clipboard is worse.
                                    TextField(existing == nil ? "Password" : "Leave empty to keep the saved one",
                                              text: $password)
                                        .textContentType(.password)
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled()
                                }
                                Controls.divider
                                Controls.toggle(String(localized: "Remember it"), systemImage: "lock", isOn: $rememberPassword)

                            case .key:
                                Controls.divider
                                keySection
                            }
                        }
                    }

                    SSHForwardsCard(forwards: $forwards)

                    // Only once something is typed: a form that scolds before the first keystroke reads as an error on arrival.
                    if let problem, !hostname.isEmpty || !username.isEmpty {
                        Text(Self.sentence(for: problem))
                            .font(.caption)
                            .foregroundStyle(ColorPalette.caution)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 16)
                    }

                    // A filled button, not a toolbar "Save": that sits at the weight of "Cancel" and reads as another way out.
                    Button {
                        commit()
                    } label: {
                        Text(existing == nil ? "Add server" : "Save changes")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .tint(ColorPalette.accent)
                    .foregroundStyle(.white)
                    .disabled(!canSave)
                    .padding(.top, 4)
                }
                .padding(18)
            }
            .pageBackdrop()
            .navigationTitle(existing == nil ? "New Server" : "Edit Server")
            .navigationBarTitleDisplayMode(.inline)
            .sheetToolbar(onCancel: { dismiss() }, confirm: "Save", canConfirm: canSave) { commit() }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $isChoosingPasscode) {
            SSHPasscodePicker { chosenPasscode = $0 }
                .formSheetBackground()
        }
        .sheet(isPresented: $isChoosingKey) {
            SSHKeyImportSheet(existing: key, defaultLabel: keyLabel) { chosen in
                key = chosen
                keyIsNew = true
                // Cleared so switching back to Key does not show a stale "Copied" tick.
                hasCopiedKey = false
            }
            .formSheetBackground()
        }
    }

    @ViewBuilder
    private var keySection: some View {
        if let key {
            SSHKeyCard(key: key, hasCopied: $hasCopiedKey)

            Controls.divider
            HStack(spacing: 18) {
                Button("Replace") { isChoosingKey = true }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(ColorPalette.accent)
                Button("Remove", role: .destructive) {
                    // A removal is a change although its value is nil: the model reads a Key host with no key and `keyIsNew` as "forget what is stored", and the host does not record which method it uses, the credential does.
                    self.key = nil
                    keyIsNew = true
                }
                .font(.subheadline.weight(.medium))
                Spacer(minLength: 0)
            }
        } else {
            Button {
                isChoosingKey = true
            } label: {
                Label("Add a key", systemImage: "key.horizontal")
                    .font(.subheadline.weight(.medium))
            }
            .buttonStyle(.plain)
            .foregroundStyle(ColorPalette.accent)
        }
    }

    /// The comment tells entries in `authorized_keys` apart; `user@host` is the convention.
    private var keyLabel: String {
        let user = username.trimmingCharacters(in: .whitespaces)
        let host = hostname.trimmingCharacters(in: .whitespaces)
        guard !user.isEmpty, !host.isEmpty else { return key?.comment ?? "" }
        return "\(user)@\(host)"
    }

    private var signInFooter: String {
        Self.signInFooter(method: method, isKeyRemoved: key == nil && keyIsNew)
    }

    private var lockFooter: String { Self.lockFooter(lock) }

    /// The hint is a placeholder so an untouched field is visibly empty.
    private func field(
        _ title: String,
        systemImage: String,
        text: Binding<String>,
        hint: String,
        keyboard: UIKeyboardType = .URL
    ) -> some View {
        Controls.row(title, systemImage: systemImage) {
            // The keyboard is a parameter: set from outside, the `.URL` below won and the port field opened letters.
            TextField(hint, text: text)
                .multilineTextAlignment(.trailing)
                .foregroundStyle(ColorPalette.ink)
                // iOS capitalising `box.example.com` resolves to nothing, and the failure is a refused connection pointing at nothing.
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(keyboard)
        }
    }

    private func commit() {
        guard let portNumber, canSave else { return }

        var host = existing ?? SSHHost(hostname: hostname, username: username)
        host.name = name.trimmingCharacters(in: .whitespaces)
        host.hostname = hostname.trimmingCharacters(in: .whitespaces)
        host.port = portNumber
        host.username = username.trimmingCharacters(in: .whitespaces)
        host.lock = lock
        // Replaced whole rather than merged by id, as the card already did: a merge is a second rule about which list wins.
        host.forwards = forwards

        onSave(host, SSHHostSecrets(
            credential: credentialChange,
            rememberPassword: rememberPassword,
            // Only for a server that will use one: a passcode left by a switch back to Nothing must not be stored.
            passcode: lock == .passcode ? chosenPasscode : nil
        ))
        dismiss()
    }

    /// `.unchanged` is the common answer: editing a port must not rewrite the keychain, and an empty password box on a saved host means the saved one stands.
    private var credentialChange: SSHSecretChange {
        switch method {
        case .password:
            // An empty box means "keep what is saved"; forgetting is the row's own menu.
            return password.isEmpty ? .unchanged : .use(.password(password))
        case .key:
            guard keyIsNew else { return .unchanged }
            guard let key else { return .forget }
            return .use(.key(key))
        }
    }
}
