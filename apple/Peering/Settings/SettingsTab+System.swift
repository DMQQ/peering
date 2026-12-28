import PeeringKit
import MessageUI
import RemoteCore
import SSHCore
import SwiftUI
import UIKit

extension SettingsTab {
    var pipSection: some View {
        Controls.card(
            String(localized: "Picture in Picture")
        ) {
            Controls.toggle(String(localized: "Float automatically"), systemImage: "pip", isOn: $pipAutoStart)
                .onChange(of: pipAutoStart) { _, on in model.setPiPAutoStart(on) }
        }
    }

    /// Not a control: there is nothing to switch, the banner is raised because a shell stopped. The state printed is the system permission, not our preference; a row saying On beside a refused permission would claim something the app cannot do.
    var notificationsSection: some View {
        Controls.card(
            String(localized: "Notifications"),
            footer: String(localized: "When a terminal on your Mac stops to wait for your answer, you get a notification if Peering is not on screen. To turn notifications on or off, open the Settings app, then Notifications, then Peering.")
        ) {
            Controls.row(String(localized: "Terminal needs you"), systemImage: "bell.badge", stacksAtLargeText: true) {
                Text(model.notificationsAuthorized ? "On" : "Off")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Controls.divider

            // The device's half of the same question: a Mac reaches this phone with no session through a push to a token iOS gives it, and a missing token looks from the Mac like a failed send. A reason is shown when there is one, as the only place this failure is visible.
            Controls.row(String(localized: "Your Mac can alert this device"), systemImage: "antenna.radiowaves.left.and.right", stacksAtLargeText: true) {
                Text(model.pushRegistration ?? "No")
                    .font(.subheadline)
                    .foregroundStyle(model.pushRegistration == nil ? .secondary : ColorPalette.caution)
            }

            Controls.divider

            Controls.toggle(String(localized: "Notify me only for decisions"), systemImage: "hand.raised", isOn: $agentDecisionsOnly)
                .onChange(of: agentDecisionsOnly) { _, _ in model.agentAlertPreferenceChanged() }
                .accessibilityHint(Text("Agent chats alert you when they need an approval or an answer, not when a turn finishes."))
        }
    }
}
