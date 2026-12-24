import AppKit
import RemoteCore
import SwiftUI

extension HostStatusView {
    var settingsSection: some View {
        VStack(alignment: .leading, spacing: 24) {
            settingsGroup("General") {
                LaunchAtLoginRow()
                rowDivider
                LargerTextRow()
                rowDivider
                TerminalHooksRow(controller: model.terminalHooks)
            }
            settingsGroup("Reachable when you're away") {
                KeepAwakeRow()
                rowDivider
                KeepAwakeScheduleRow()
                rowDivider
                WakeScheduleRow()
                rowDivider
                LidCloseSleepRow()
            }
            settingsGroup("Privacy") {
                trustNote
                rowDivider
                analyticsRow
            }
            if !model.permissions.allRequiredGranted {
                permissionsSection
            }
            settingsGroup("Storage") { CleanupRow() }
            aboutSection
        }
    }

    private var rowDivider: some View { Divider().padding(.leading, 52) }

    func settingsGroup<Content: View>(_ title: LocalizedStringKey, @ViewBuilder rows: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(HostDisplayFont.display(17))
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) { rows() }
                .hostPanel()
        }
    }

    /// The build number Sparkle compares against the update feed.
    static var versionText: String {
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return String(localized: "Version \(build)")
    }

    var analyticsRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "chart.bar")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(analyticsEnabled ? HostPalette.ink : HostPalette.muted)
                .frame(width: 26, height: 26)

            VStack(alignment: .leading, spacing: 2) {
                Text("Share anonymous usage statistics")
                    .font(.subheadline.weight(.medium))
                Text("Counts of which screens and features are used, how the picture and connection behave, and crash reports. Never your screen, files, commands or names, and nothing that identifies you or this Mac.")
                    .hostCaption()
            }

            Spacer(minLength: 12)

            Toggle("", isOn: $analyticsEnabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(HostPalette.accent)
                .onChange(of: analyticsEnabled) { _, enabled in
                    PostHogConfiguration.setEnabled(enabled)
                }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}
