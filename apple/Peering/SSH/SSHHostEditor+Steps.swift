import SSHCore
import SwiftUI

extension SSHHostEditor {
    var heading: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(existing == nil ? String(localized: "Add a server") : String(localized: "Edit server"))
                .font(DisplayFont.display(.largeTitle))
                .foregroundStyle(ColorPalette.ink)
            Text("Four short steps. Nothing is installed on the server.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.bottom, 22)
    }

    private var stepStates: [SSHSetupStepState] {
        SSHHostDraft.stepStates(
            hostname: hostname,
            username: username,
            port: port,
            // An empty password is fine: the server asks when it is opened.
            hasSignIn: method == .password || key != nil || (existing != nil && !keyIsNew),
            hasLock: lock != .passcode || hasPasscode
        )
    }

    private func step<Content: View>(
        _ number: Int,
        _ title: String,
        isLast: Bool = false,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        let state: GuideStepState = switch stepStates[number - 1] {
        case .done: .done
        case .current: .current
        case .pending: .pending
        }
        return GuideStepRow(number: number, state: state, title: title, isLast: isLast, content: content)
    }

    var steps: some View {
        VStack(alignment: .leading, spacing: 0) {
            step(1, String(localized: "Where is it?")) {
                box {
                    field(String(localized: "Host"), systemImage: "network", text: $hostname, hint: "box.example.com")
                    Controls.divider
                    field(String(localized: "Port"), systemImage: "number", text: $port, hint: "22", keyboard: .numberPad)
                }
            }
            step(2, String(localized: "Who signs in?")) {
                box {
                    field(String(localized: "User"), systemImage: "person", text: $username, hint: "root")
                    Controls.divider
                    field(String(localized: "Name"), systemImage: "tag", text: $name, hint: String(localized: "Optional"))
                }
            }
            step(3, String(localized: "How do you sign in?")) {
                signInFields
                note(signInFooter)
            }
            step(4, String(localized: "Lock it on this iPhone"), isLast: true) {
                lockFields
                note(lockFooter)
            }
        }
    }

    private var signInFields: some View {
        box {
            Picker("Using", selection: $method) {
                Text("Password").tag(Method.password)
                Text("Key").tag(Method.key)
            }
            .pickerStyle(.segmented)

            switch method {
            case .password:
                HStack(spacing: 11) {
                    Controls.icon("key")
                    // Shown rather than dotted: hiding a password the user is checking against the clipboard is worse.
                    TextField(existing == nil ? "Password" : "Leave empty to keep the saved one", text: $password)
                        .textContentType(.password)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Controls.divider
                Controls.toggle(String(localized: "Remember it"), systemImage: "lock", isOn: $rememberPassword)

            case .key:
                keySection
            }
        }
    }

    private var lockFields: some View {
        box {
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

    private func box<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) { content() }
            .font(.subheadline)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardBackground()
    }

    private func note(_ text: String) -> some View {
        Text(.init(text))
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Only once something is typed: a form that scolds before the first keystroke reads as an error on arrival.
    @ViewBuilder
    var problemSentence: some View {
        if let problem, !hostname.isEmpty || !username.isEmpty {
            Text(Self.sentence(for: problem))
                .font(.caption)
                .foregroundStyle(ColorPalette.caution)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)
        }
    }

    @ViewBuilder
    var keySection: some View {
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
    var keyLabel: String {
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
    func field(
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
}
