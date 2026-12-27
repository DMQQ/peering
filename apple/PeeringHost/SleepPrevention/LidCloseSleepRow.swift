import Foundation
import RemoteCore
import SwiftUI

/// The row for "keep running with the lid closed", and the explanation it owes before it does
/// anything.
struct LidCloseSleepRow: View {
    @Environment(HostModel.self) private var model
    private var lidClose: LidCloseSleepSwitch { model.sleepPrevention.lidClose }
    @State private var explaining = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                Image(systemName: "laptopcomputer.and.arrow.down")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(lidClose.isOn ? HostPalette.ink : HostPalette.muted)
                    .frame(width: 26, height: 26)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Keep running with the lid closed")
                        .font(.subheadline.weight(.medium))
                    Text("Needs your administrator password once. The Mac then does not sleep at all, so keep it out of bags.")
                        .hostCaption()
                }

                Spacer(minLength: 12)

                // A spinner in place of the switch while the password dialog is up, because the
                // switch cannot move until there is an answer and a control that ignores a click
                // reads as broken.
                if lidClose.isBusy {
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: 26)
                } else {
                    Toggle("", isOn: Binding(get: { lidClose.isOn }, set: apply))
                        .hostSwitch()
                }
            }

            if let failure = lidClose.failure {
                Text(failure)
                    .hostCaption(HostPalette.danger)
                    .padding(.leading, 38)
            }

            // The switch and the machine disagree, as after the rule was removed by hand or another tool cleared the setting.
            if lidClose.isOn, !model.sleepPrevention.keepAwakeWithheld,
               lidClose.systemState == .off {
                Text("Switched on, but this Mac is not doing it: pmset reports the setting as off. Switch this off and on again to put it back.")
                    .hostCaption(HostPalette.danger)
                    .padding(.leading, 38)
            }

            if lidClose.ruleInstalled == true {
                HStack(spacing: 6) {
                    Text("The administrator rule covers only \(LidCloseSleep.command(disabled: true)) and \(LidCloseSleep.command(disabled: false)).")
                        .hostCaption()

                    Button {
                        Task { await lidClose.removeRule() }
                    } label: {
                        Text("Remove it").underline()
                    }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(HostPalette.muted)
                    .help("Deletes /etc/sudoers.d/peering-sleep and lets this Mac sleep normally again, in one administrator prompt.")
                }
                .padding(.leading, 38)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .alert("Keep running with the lid closed?", isPresented: $explaining) {
            Button("Install the rule") { Task { await lidClose.enable() } }
            Button("Not now", role: .cancel) {}
        } message: {
            Text(explanation)
        }
        .task { await lidClose.checkRule() }
    }

    /// The price, before anything is asked for.
    private var explanation: String {
        String(localized: """
        macOS keeps a Mac awake with its lid shut only through pmset, and that needs administrator \
        rights. Peering will ask for your password once and leave a rule at \
        /etc/sudoers.d/peering-sleep.

        The rule allows exactly two commands, run as root: \(LidCloseSleep.command(disabled: true)) \
        and \(LidCloseSleep.command(disabled: false)). Nothing else becomes possible, and removing \
        the rule takes it all back.

        While it is on, the Mac does not sleep at all, on battery included, so leave it open to the \
        air rather than shut in a bag. Peering turns it back off when it quits and when you switch \
        this off.
        """)
    }

    /// The switch asks first or acts, depending on whether the price has been paid before.
    private func apply(_ wanted: Bool) {
        if wanted, lidClose.ruleInstalled != true {
            explaining = true
        } else {
            Task { await lidClose.set(wanted) }
        }
    }
}
