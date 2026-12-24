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

    @Environment(\.dismiss) var dismiss

    @State var name: String
    @State var hostname: String
    @State var port: String
    @State var username: String
    @State var method: Method
    @State var password = ""
    @State var rememberPassword = true
    @State var key: SSHKeyPair?
    /// A key already there and left alone is not re-saved: a keychain write per port edit could drop a key replaced elsewhere.
    @State var keyIsNew = false
    @State var isChoosingKey = false
    @State var hasCopiedKey = false
    @State var lock: SSHHostLock
    @State var forwards: [SSHPortForward]
    @State var chosenPasscode: String?
    @State var isChoosingPasscode = false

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

    var hasPasscode: Bool {
        chosenPasscode != nil || hasStoredPasscode
    }

    var problem: SSHHostDraftProblem? {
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

    var canSave: Bool { problem == nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    heading
                    steps
                    SSHForwardsCard(forwards: $forwards)
                        .padding(.top, 24)
                    problemSentence
                }
                .padding(18)
            }
            .scrollDismissesKeyboard(.interactively)
            .pageBackdrop()
            .navigationBarTitleDisplayMode(.inline)
            .sheetToolbar(
                onCancel: { dismiss() },
                confirm: existing == nil ? "Add" : "Save",
                canConfirm: canSave
            ) { commit() }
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

    func commit() {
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
