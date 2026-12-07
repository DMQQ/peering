import LocalAuthentication
import PeeringKit
import RemoteCore
import SwiftUI
import os

private let unlockSheetLog = Logger(subsystem: "pl.dmq.peering", category: "unlock")

/// Types the Mac's login password on its lock screen, from the keychain behind Face ID or typed once and saved.
struct MacUnlockSheet: View {
    let hostID: String

    @Environment(SessionModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var biometry = MacBiometry.none
    @State private var hasSavedPassword = false
    @State private var isEnteringPassword = false
    @State private var password = ""
    @State private var failure: String?
    @FocusState private var passwordFocused: Bool

    var body: some View {
        VStack(spacing: 20) {
            header
            MacUnlockHostRow(name: model.shownHostName ?? String(localized: "This Mac"), route: MacUnlockCopy.route(for: model.connectionPath))
            if isEnteringPassword { passwordField }
            if let failure {
                Text(failure)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
            }
            VStack(spacing: 6) {
                primaryButton
                if !isEnteringPassword {
                    Button(String(localized: "Type password")) { startEntering() }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.7))
                        .frame(height: 40)
                }
            }
        }
        .padding(24)
        .overlay(alignment: .topTrailing) { closeButton }
        .presentationDetents([.height(isEnteringPassword ? 420 : 370)])
        .presentationBackground(ColorPalette.backdrop)
        .onAppear(perform: load)
    }

    private var header: some View {
        VStack(spacing: 14) {
            Image(systemName: "lock.fill")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(ColorPalette.ink)
                .frame(width: 60, height: 60)
                .overlay(Circle().strokeBorder(.white.opacity(0.18)))
            Text(String(localized: "Unlock your Mac"))
                .font(DisplayFont.display(.title2))
                .foregroundStyle(ColorPalette.ink)
        }
        .padding(.top, 8)
    }

    private var passwordField: some View {
        SecureField(String(localized: "Mac password"), text: $password)
            .textContentType(.password)
            .focused($passwordFocused)
            .submitLabel(.go)
            .onSubmit(submitTyped)
            .padding(12)
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.14)))
    }

    private var primaryButton: some View {
        Button(action: primaryAction) {
            Label(primaryTitle, systemImage: primarySymbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(ColorPalette.onInk)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(ColorPalette.ink.opacity(canSubmit ? 1 : 0.4), in: Capsule())
        }
        .buttonStyle(RailButtonStyle(scale: 0.97, haptic: true))
        .disabled(!canSubmit)
    }

    private var closeButton: some View {
        Button { dismiss() } label: {
            Image(systemName: "xmark")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white.opacity(0.7))
                .frame(width: 32, height: 32)
                .overlay(Circle().strokeBorder(.white.opacity(0.14)))
        }
        .buttonStyle(RailButtonStyle())
        .padding(16)
        .accessibilityLabel(String(localized: "Close"))
    }

    private var primary: MacUnlockCopy.Primary {
        isEnteringPassword ? .enterPassword : MacUnlockCopy.primary(hasSavedPassword: hasSavedPassword, biometry: biometry)
    }

    private var canSubmit: Bool { !isEnteringPassword || !password.isEmpty }

    private var primaryTitle: String {
        switch primary {
        case .continueWith(.faceID): return String(localized: "Continue with Face ID")
        case .continueWith(.touchID): return String(localized: "Continue with Touch ID")
        case .continueWith(.opticID): return String(localized: "Continue with Optic ID")
        case .continueWith(.none), .enterPassword:
            return isEnteringPassword ? String(localized: "Unlock") : String(localized: "Enter password")
        }
    }

    private var primarySymbol: String {
        switch primary {
        case .continueWith(.faceID): return "faceid"
        case .continueWith(.touchID): return "touchid"
        case .continueWith(.opticID): return "opticid"
        case .continueWith(.none), .enterPassword: return "lock.open.fill"
        }
    }

    private func load() {
        let context = LAContext()
        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) {
            switch context.biometryType {
            case .faceID: biometry = .faceID
            case .touchID: biometry = .touchID
            case .opticID: biometry = .opticID
            default: biometry = .none
            }
        }
        hasSavedPassword = model.hasMacPassword(hostID: hostID)
    }

    private func primaryAction() {
        switch primary {
        case .enterPassword:
            if isEnteringPassword { submitTyped() } else { startEntering() }
        case .continueWith:
            unlockWithSavedPassword()
        }
    }

    private func startEntering() {
        failure = nil
        isEnteringPassword = true
        passwordFocused = true
    }

    private func submitTyped() {
        guard !password.isEmpty else { return }
        let typed = password
        do {
            try MacPasswordStore().save(typed, hostID: hostID)
        } catch {
            // Typed anyway: a phone with no passcode or no biometrics cannot keep it, but can still unlock this once.
            unlockSheetLog.error("the Mac password could not be saved: \(String(describing: error), privacy: .public)")
        }
        type(typed)
    }

    private func unlockWithSavedPassword() {
        failure = nil
        let hostID = hostID
        let reason = String(localized: "Unlock your Mac")
        Task {
            let result = await Task.detached { try MacPasswordStore().password(hostID: hostID, reason: reason) }.result
            switch result {
            case .success(let saved?):
                type(saved)
            case .success(nil):
                hasSavedPassword = false
                startEntering()
            case .failure:
                failure = String(localized: "Face ID did not unlock the saved password. Try again, or type it.")
            }
        }
    }

    private func type(_ secret: String) {
        let displayID = model.remoteNotice?.lockedDisplayID
        dismiss()
        Task { await model.typeMacPassword(secret, lockedDisplayID: displayID) }
    }
}
