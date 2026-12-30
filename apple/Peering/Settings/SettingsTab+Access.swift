import PeeringKit
import MessageUI
import RemoteCore
import SSHCore
import SwiftUI
import UIKit

extension SettingsTab {
    var remoteAccessSection: some View {
        Controls.card(
            String(localized: "Remote access"),
            footer: model.phase == .ready
                ? String(localized: "Relay connects across networks. Privacy mode dims the Mac's displays without stopping the stream.")
                : String(localized: "Relay connects across networks.")
        ) {
            Controls.toggle(String(localized: "Allow relay connections"), systemImage: "network", isOn: $allowsRelay)
            // Per session: the Mac is only told while one is live, and it is undone on disconnect.
            if model.phase == .ready {
                Controls.divider
                Controls.toggle(String(localized: "Privacy mode"), systemImage: "moon.fill", isOn: Binding(
                    get: { model.privacyModeEnabled },
                    set: { model.setPrivacyMode($0) }
                ))
            }

            // The subscription's door for everybody else: the paywall was otherwise reachable only by the relay refusing for quota. Hidden for anyone who paid and while the store has not answered, so it never flashes at a subscriber.
            if let reason = model.entitlement.paywall(at: .settings) {
                Controls.divider
                Button { model.paywallReason = reason } label: {
                    Controls.row(Self.plansRowTitle(for: reason), systemImage: "lock.open") {
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(RailButtonStyle(scale: 0.99))
            }
        }
    }

    /// The row names what the paywall behind it will say, so nobody reads "upgrade" over a plan they may already hold or a free tier they do not have.
    private static func plansRowTitle(for reason: Entitlement.PaywallReason) -> String {
        switch reason {
        case .trial: String(localized: "Unlock Peering")
        case .restore: String(localized: "Plans and purchases")
        case .upgrade, .firstSession, .runningLow, .quotaExhausted: String(localized: "Upgrade to Pro")
        }
    }

    var securitySection: some View {
        Controls.card(
            String(localized: "Security and privacy"),
            footer: String(localized: "Usage statistics are anonymous counts of app opens and sessions, with the app version and your plan. Never your screen, files, keystrokes or Macs.")
        ) {
            Controls.toggle(String(localized: "Require \(DeviceAuthentication.biometryName) on open"), systemImage: DeviceAuthentication.biometrySymbol, isOn: Binding(
                get: { requiresBiometricUnlock },
                set: { requested in
                    guard requested else {
                        requiresBiometricUnlock = false
                        return
                    }
                    Task {
                        if await DeviceAuthentication.authenticate(
                            reason: String(localized: "Protect access to your paired Macs.")
                        ) {
                            requiresBiometricUnlock = true
                        }
                    }
                }
            ))
            .disabled(!DeviceAuthentication.isAvailable)
            Controls.divider
            Controls.toggle(String(localized: "Share anonymous usage statistics"), systemImage: "chart.bar", isOn: $analyticsEnabled)
                .onChange(of: analyticsEnabled) { _, enabled in PostHogConfiguration.setEnabled(enabled) }
        }
    }

    var trustedMacsSection: some View {
        Controls.card(String(localized: "Trusted Macs")) {
            ForEach(Array(model.pairedHostIDs.enumerated()), id: \.element) { index, hostID in
                Controls.row(model.displayName(forHostID: hostID) ?? hostID, systemImage: "macbook", stacksAtLargeText: true) {
                    Button(role: .destructive) { forgetTarget = hostID } label: {
                        Text("Forget").minimumHitArea()
                    }
                    .font(.subheadline)
                    .foregroundStyle(ColorPalette.danger)
                }
                if index < model.pairedHostIDs.count - 1 { Controls.divider }
            }
        }
        .alert("Forget this Mac?", isPresented: Binding(get: { forgetTarget != nil }, set: { if !$0 { forgetTarget = nil } })) {
            Button("Forget", role: .destructive) {
                if let forgetTarget { model.forget(hostID: forgetTarget) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Everything kept here about this Mac is deleted. A Mac with the latest Peering also unpairs this device, stops its terminals and agents, and deletes its chats and routines.")
        }
    }

    var damagedPairingsSection: some View {
        Controls.card(
            String(localized: "Paired Macs"),
            footer: String(localized: "The pairings saved on this iPhone are damaged and cannot be read. Reset them to pair your Macs again. No new pairing is saved until then.")
        ) {
            Controls.row(String(localized: "Damaged pairings"), systemImage: "exclamationmark.triangle", stacksAtLargeText: true) {
                ResetPairedMacsButton(model: model)
                    .font(.subheadline)
                    .foregroundStyle(ColorPalette.danger)
            }
        }
    }

    var identitySection: some View {
        Controls.card(
            String(localized: "Device identity")
        ) {
            Controls.row(String(localized: "Device ID"), systemImage: "number", stacksAtLargeText: true) {
                Text(model.device.id)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Controls.divider

            Controls.row(String(localized: "Private key"), systemImage: "key.fill", stacksAtLargeText: true) {
                Text("P-256 · in Keychain")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Controls.divider

            Controls.row(String(localized: "Paired Macs"), systemImage: "macbook", stacksAtLargeText: true) {
                Text("\(model.pairedHostIDs.count)")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
    }
}
