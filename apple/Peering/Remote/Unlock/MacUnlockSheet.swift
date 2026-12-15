import LocalAuthentication
import PeeringKit
import RemoteCore
import SwiftUI
import os

private let unlockSheetLog = Logger(subsystem: "pl.dmq.peering", category: "unlock")

/// Types the Mac's login password on its lock screen, from the keychain behind Face ID or typed once and saved.
struct MacUnlockSheet: View {
    let hostID: String
    var purpose = MacPasswordPurpose.unlock

    @Environment(SessionModel.self) var model
    @Environment(\.dismiss) private var dismiss
    @State private var biometry = MacBiometry.none
    @State private var hasSavedPassword = false
    @State private var isEnteringPassword = false
    @State private var password = ""
    @State private var failure: String?
    @State private var remembersPassword = true
    @State private var isUnlocking = false
    @State private var contentHeight: CGFloat = 300
    @FocusState private var passwordFocused: Bool

    var body: some View {
        VStack(spacing: 18) {
            header
            promptWords
            if isEnteringPassword {
                passwordField
                Toggle(String(localized: "Remember on this iPhone"), isOn: $remembersPassword)
                    .font(.subheadline)
                    .tint(ColorPalette.accent)
            }
            if let failure {
                Text(failure)
                    .font(.footnote)
                    .foregroundStyle(ColorPalette.onGlassSecondary)
                    .multilineTextAlignment(.center)
            }
            VStack(spacing: 6) {
                primaryButton
                if !isEnteringPassword {
                    Button(String(localized: "Type password")) { startEntering() }
                        .font(.body.weight(.medium))
                        .foregroundStyle(ColorPalette.onGlassSecondary)
                        .frame(height: 36)
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 28)
        .padding(.bottom, 14)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        .overlay(alignment: .topTrailing) { SheetCloseButton() }
        // The system's own sheet: on iOS 26 a short detent floats as glass, which is what the rest of iOS uses for a prompt like this.
        .presentationDetents([.height(max(contentHeight, 220))])
        .presentationDragIndicator(.hidden)
        .animation(Motion.settle, value: isEnteringPassword)
        // Closed with its button only: a stray swipe lost the prompt while the Mac stayed locked.
        .interactiveDismissDisabled()
        .onAppear {
            model.showKeyboard = false
            load()
        }
    }

    private var passwordField: some View {
        SecureField(String(localized: "Mac password"), text: $password)
            .textContentType(.password)
            .focused($passwordFocused)
            .submitLabel(.go)
            .onSubmit(submitTyped)
            .padding(.horizontal, 16)
            .frame(height: 50)
            .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var primaryButton: some View {
        Button(action: primaryAction) {
            // The label keeps its place while unlocking and the spinner is laid over it: in the layout, a spinner taller than the line grew the button.
            Label(primaryTitle, systemImage: primarySymbol)
                .opacity(isUnlocking ? 0 : 1)
                .accessibilityHidden(isUnlocking)
                .overlay {
                    if isUnlocking {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text(String(localized: "Unlocking…"))
                        }
                        .fixedSize()
                    }
                }
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity)
        }
        .modifier(ProminentCapsule())
        .disabled(!canSubmit || isUnlocking)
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
        guard remembersPassword else {
            type(typed)
            return
        }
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
        let reason = title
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

    /// Stays up until the Mac reports it is unlocked, which closes the sheet (see ``MacUnlockCoordinator``); still locked after a few seconds means the password was wrong.
    private func type(_ secret: String) {
        let displayID = model.remoteNotice?.lockedDisplayID
        failure = nil
        isUnlocking = true
        passwordFocused = false
        Task {
            switch purpose {
            case .unlock: await model.typeMacPassword(secret, lockedDisplayID: displayID)
            case .authorize: model.typeAuthorizationPassword(secret)
            }
            try? await Task.sleep(for: .seconds(5))
            guard isUnlocking else { return }
            isUnlocking = false
            password = ""
            failure = purpose == .unlock
                ? String(localized: "The Mac is still locked. Check the password and try again.")
                : String(localized: "The Mac is still asking. Check the password and try again.")
            startEntering()
        }
    }
}

/// White capsule: glass on iOS 26, a filled button before it.
/// The large control size sets the height: a fixed label height on top of it made a capsule about 70 points tall.
struct ProminentCapsule: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.buttonStyle(.glassProminent).styled
        } else {
            content.buttonStyle(.borderedProminent).styled
        }
    }
}

private extension View {
    var styled: some View {
        tint(.white).foregroundStyle(.black).buttonBorderShape(.capsule).controlSize(.large)
    }
}

#if DEBUG
#Preview("Locked, same Wi-Fi, no saved password") {
    MacUnlockSheet(hostID: PreviewMacs.studio.id)
        .previewEnvironment(.connected(.lan))
}

#Preview("Password prompt") {
    MacUnlockSheet(hostID: PreviewMacs.studio.id, purpose: .authorize)
        .previewEnvironment(.connected(.lan))
}

#Preview("Locked, over the relay") {
    MacUnlockSheet(hostID: PreviewMacs.studio.id)
        .previewEnvironment(.connected(.relay))
}
#endif
