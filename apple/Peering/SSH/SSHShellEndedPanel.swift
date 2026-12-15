import SSHCore
import SwiftUI

/// In place of the keys and the field once a shell has ended: what went wrong in words, and the way on. A shell that never opened leads with the fix for its failure; one that ran offers to reconnect.
struct SSHShellEndedPanel: View {
    let terminal: SSHTerminal
    let signsInWithKey: Bool
    let act: (SSHRecovery) -> Void

    @State private var isConfirmingForget = false

    private var recoveries: [SSHRecovery] {
        guard let failure = terminal.failure, !terminal.hasBeenLive else { return [.retry] }
        return failure.recoveries(signsInWithKey: signsInWithKey)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                IconTile(symbol: symbol, size: 36)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(ColorPalette.ink)
                    if let reason = terminal.endReason {
                        Text(reason)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)

            HStack(spacing: 10) {
                ForEach(Array(recoveries.enumerated()), id: \.offset) { index, recovery in
                    button(recovery, isPrimary: index == 0)
                }
            }
        }
        .padding(16)
        .cardBackground()
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .alert(String(localized: "Forget the old key?"), isPresented: $isConfirmingForget) {
            Button(String(localized: "Cancel"), role: .cancel) {}
            Button(String(localized: "Forget and connect"), role: .destructive) { act(.forgetKey) }
        } message: {
            Text("Only if you know why it changed, such as a server you reinstalled. The next connection shows the new key's fingerprint for you to check before anything is sent.")
        }
    }

    private func button(_ recovery: SSHRecovery, isPrimary: Bool) -> some View {
        Button {
            if recovery == .forgetKey { isConfirmingForget = true } else { act(recovery) }
        } label: {
            Label(label(recovery), systemImage: symbol(recovery))
                .labelStyle(.titleAndIcon)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .modifier(RecoveryCapsule(isPrimary: isPrimary))
        }
        .buttonStyle(RailButtonStyle(scale: 0.97))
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

/// Primary is the filled blue of the screen's main action; the other is an outline at the same height, so the pair reads as one row.
private struct RecoveryCapsule: ViewModifier {
    let isPrimary: Bool

    func body(content: Content) -> some View {
        if isPrimary {
            content.primaryCapsule()
        } else {
            content
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(ColorPalette.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .overlay(Capsule().strokeBorder(.white.opacity(0.18)))
                .contentShape(Capsule())
        }
    }
}
