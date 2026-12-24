import PeeringKit
import SSHCore
import SwiftUI

extension SSHTab {
    // MARK: - Connecting

    /// Straight to open, bypassing the lock gate on purpose: the user is already signed in to this machine.
    func openAnother(_ host: SSHHost) {
        if let stored = model.storedCredential(for: host) {
            model.open(host, credential: stored, remember: false)
        } else {
            model.pendingPasswordHost = host
        }
    }

    func passwordSheet(for host: SSHHost) -> some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(host.displayName)
                        .font(DisplayFont.display(.title2))
                        .foregroundStyle(ColorPalette.ink)
                    Text(host.detail)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }

                TextField("Password", text: $password)
                    .textContentType(.password)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(14)
                    .background(ColorPalette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .onSubmit { commitPassword(for: host) }

                Toggle("Remember it", isOn: $rememberPassword)
                    .tint(ColorPalette.accent)
                    .font(.subheadline)

                Spacer(minLength: 0)
            }
            .padding(24)
            .pageBackdrop()
            // Cleared here: three paths raise the question, and a password typed at the last must not wait at the next.
            .onAppear {
                password = ""
                rememberPassword = true
            }
            .navigationTitle("Sign in")
            .navigationBarTitleDisplayMode(.inline)
            .sheetToolbar(
                onCancel: { model.pendingPasswordHost = nil },
                confirm: "Connect",
                canConfirm: !password.isEmpty
            ) { commitPassword(for: host) }
        }
        .presentationDetents([.height(340)])
        .preferredColorScheme(.dark)
    }

    private func commitPassword(for host: SSHHost) {
        guard !password.isEmpty else { return }
        model.open(host, credential: .password(password), remember: rememberPassword)
        password = ""
        model.pendingPasswordHost = nil
    }

    // MARK: - The first-sight key

    func keyPromptSheet(_ prompt: SSHKeyPrompt) -> some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Is this the right machine?")
                        .font(DisplayFont.display(.title2))
                        .foregroundStyle(ColorPalette.ink)
                    Text("This is the first time you have connected to \(prompt.prompt.endpoint.display). Check its fingerprint against the server itself. Most providers show it in their console, and `ssh-keygen -lf` prints it on the box.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(prompt.prompt.algorithm)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(prompt.prompt.fingerprint)
                        .font(.system(size: 14, design: .monospaced))
                        .foregroundStyle(ColorPalette.ink)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                Spacer(minLength: 0)
            }
            .padding(24)
            .pageBackdrop()
            .navigationTitle("New server")
            .navigationBarTitleDisplayMode(.inline)
            .sheetToolbar(onCancel: { model.answerKeyPrompt(false) }, confirm: "Trust") {
                model.answerKeyPrompt(true)
            }
        }
        .interactiveDismissDisabled()
        .presentationDetents([.height(420), .large])
        .preferredColorScheme(.dark)
    }
}
