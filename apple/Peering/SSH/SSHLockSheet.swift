import SSHCore
import SwiftUI

/// Both lock kinds share one sheet, as they are one question asked two ways; two sheets would be two places to keep the name, cancel and refusal wording in step.
struct SSHLockSheet: View {
    @Environment(SSHModel.self) private var model
    let host: SSHHost

    @State private var passcode = ""
    @State private var isAskingDevice = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                header
                if host.lock == .passcode {
                    passcodeEntry
                } else {
                    deviceEntry
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity)
            .pageBackdrop()
            .navigationBarTitleDisplayMode(.inline)
            .sheetToolbar(onCancel: { model.cancelUnlock() })
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.height(host.lock == .passcode ? 640 : 380)])
        // Asked as the sheet comes up: the tap on the server is the request. A cancelled prompt leaves the button for a second attempt.
        .task {
            if host.lock == .biometrics { await askDevice() }
        }
    }

    private var header: some View {
        VStack(spacing: 6) {
            Image(systemName: "lock.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(ColorPalette.ink)
                .frame(width: 60, height: 60)
                .glassSurface(in: Circle())
                .padding(.bottom, 8)
                .accessibilityLabel("Locked")
            Text(host.displayName)
                .font(DisplayFont.display(.title2))
                .foregroundStyle(ColorPalette.ink)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            Text(host.detail)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    // MARK: - The passcode

    private var passcodeEntry: some View {
        VStack(spacing: 18) {
            PasscodeDots(
                filled: passcode.count,
                total: SSHPasscodeStore.length,
                isRejected: model.lockRejected
            )

            Text(model.lockRejected
                 ? "That passcode is not right for this server."
                 : "The passcode you set for this server, not the one for your iPhone.")
                .font(.caption)
                .foregroundStyle(model.lockRejected ? ColorPalette.danger : .secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, alignment: .center)
                .fixedSize(horizontal: false, vertical: true)

            PasscodePad(
                onDigit: { digit in
                    guard passcode.count < SSHPasscodeStore.length else { return }
                    passcode.append(String(digit))
                    if passcode.count == SSHPasscodeStore.length { submit() }
                },
                onDelete: {
                    guard !passcode.isEmpty else { return }
                    passcode.removeLast()
                }
            )
        }
    }

    private func submit() {
        let typed = passcode
        model.submit(passcode: typed, for: host)
        // Still up means the passcode was wrong; cleared so the next attempt does not start by deleting the last.
        if model.lockedHost != nil { passcode = "" }
    }

    // MARK: - The device's own answer

    private var deviceEntry: some View {
        VStack(spacing: 14) {
            Button {
                Task { await askDevice() }
            } label: {
                Label(
                    String(localized: "Unlock with \(DeviceAuthentication.biometryName)"),
                    systemImage: DeviceAuthentication.biometrySymbol
                )
                .glassButton(tint: ColorPalette.accent)
            }
            .buttonStyle(RailButtonStyle(scale: 0.98))
            .disabled(isAskingDevice || !DeviceAuthentication.canLockServers)

            // A lock nobody can answer is worse than none: reached when the device passcode was removed since the lock was set, and every tap would open a sheet with a dead button.
            Text(DeviceAuthentication.canLockServers
                 ? "This server is locked to the owner of this device."
                 : "This iPhone has no passcode set, so there is no way to answer this server's lock. Set one in Settings, or turn the lock off for this server.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func askDevice() async {
        guard !isAskingDevice else { return }
        isAskingDevice = true
        await model.unlockWithDevice(host)
        isAskingDevice = false
    }
}

#if DEBUG
#Preview("Lock, passcode") {
    SSHLockSheet(host: TerminalPreviewData.hosts[1])
        .environment(TerminalPreviewData.sshModel())
        .pageBackdrop()
}

#Preview("Lock, device owner") {
    SSHLockSheet(host: TerminalPreviewData.hosts[0])
        .environment(TerminalPreviewData.sshModel())
        .pageBackdrop()
}
#endif
