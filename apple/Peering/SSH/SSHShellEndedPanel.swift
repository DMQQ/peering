import SSHCore
import SwiftUI

/// In place of the keys and the field once a shell has ended: what went wrong in words, and one way on, with any other as a quiet link. Leaving is the bar's back button.
struct SSHShellEndedPanel: View {
    let terminal: SSHTerminal
    let signsInWithKey: Bool
    let act: (SSHRecovery) -> Void

    @State private var isConfirmingForget = false

    private var recoveries: [SSHRecovery] {
        guard let failure = terminal.failure, !terminal.hasBeenLive else { return [.retry] }
        return failure.recoveries(signsInWithKey: signsInWithKey)
    }

    /// Under a log the panel gives up its icon and size, so what the shell last said stays readable.
    private var isCompact: Bool { !terminal.output.isEmpty }

    var body: some View {
        VStack(spacing: isCompact ? 10 : 24) {
            VStack(spacing: 10) {
                if !isCompact {
                    Image(systemName: symbol)
                        .font(.system(size: 40, weight: .medium))
                        .foregroundStyle(ColorPalette.ink)
                        .frame(width: 96, height: 96)
                        .glassSurface(in: Circle())
                        .padding(.bottom, 10)
                }
                Text(title)
                    .font(DisplayFont.display(isCompact ? .title3 : .largeTitle))
                    .foregroundStyle(ColorPalette.ink)
                if let reason = terminal.endReason {
                    Text(reason)
                        .font(isCompact ? .footnote : .body)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .multilineTextAlignment(.center)
            .accessibilityElement(children: .combine)

            VStack(spacing: 4) {
                if let primary = recoveries.first { primaryButton(primary) }
                ForEach(recoveries.dropFirst(), id: \.self) { quietButton($0) }
            }
        }
        .frame(maxWidth: 420)
        .padding(.horizontal, 28)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
        .alert(String(localized: "Forget the old key?"), isPresented: $isConfirmingForget) {
            Button(String(localized: "Cancel"), role: .cancel) {}
            Button(String(localized: "Forget and connect"), role: .destructive) { act(.forgetKey) }
        } message: {
            Text("Only if you know why it changed, such as a server you reinstalled. The next connection shows the new key's fingerprint for you to check before anything is sent.")
        }
    }

    private func primaryButton(_ recovery: SSHRecovery) -> some View {
        Button { perform(recovery) } label: {
            Label(label(recovery), systemImage: symbol(recovery))
                .glassButton(tint: ColorPalette.accent)
        }
        .buttonStyle(RailButtonStyle(scale: 0.97))
    }

    private func quietButton(_ recovery: SSHRecovery) -> some View {
        Button { perform(recovery) } label: {
            Text(label(recovery))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(ColorPalette.ink)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(RailButtonStyle(scale: 0.97))
    }

    private func perform(_ recovery: SSHRecovery) {
        if recovery == .forgetKey { isConfirmingForget = true } else { act(recovery) }
    }

    private var title: String {
        guard !terminal.hasBeenLive, let failure = terminal.failure else {
            return String(localized: "This shell has ended")
        }
        switch failure {
        case .nameNotFound: return String(localized: "Server not found")
        case .refused: return String(localized: "Nothing is listening on that port")
        case .unreachable: return String(localized: "Server unreachable")
        case .timedOut: return String(localized: "The server did not answer")
        case .signInRejected: return String(localized: "Sign-in turned down")
        case .hostKeyChanged: return String(localized: "The server's key has changed")
        case .hostKeyRejected: return String(localized: "Key not trusted")
        case .other: return String(localized: "Could not connect")
        }
    }

    private var symbol: String {
        guard !terminal.hasBeenLive, let failure = terminal.failure else { return "powerplug" }
        switch failure {
        case .hostKeyChanged, .hostKeyRejected: return "exclamationmark.shield"
        case .signInRejected: return "person.badge.key"
        default: return "network.slash"
        }
    }

    private func label(_ recovery: SSHRecovery) -> String {
        switch recovery {
        case .retry: return terminal.hasBeenLive ? String(localized: "Reconnect") : String(localized: "Try again")
        case .askPassword: return String(localized: "Sign in again")
        case .forgetKey: return String(localized: "Forget old key")
        case .edit: return String(localized: "Edit server")
        }
    }

    private func symbol(_ recovery: SSHRecovery) -> String {
        switch recovery {
        case .retry: return "arrow.clockwise"
        case .askPassword: return "key"
        case .forgetKey: return "key.slash"
        case .edit: return "pencil"
        }
    }
}

