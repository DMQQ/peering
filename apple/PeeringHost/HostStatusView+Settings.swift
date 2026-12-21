import AppKit
import RemoteCore
import SwiftUI

extension HostStatusView {
    var settingsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeading(String(localized: "Settings"), detail: String(localized: "Options for this Mac host."))

            VStack(spacing: 0) {
                LaunchAtLoginRow()

                Divider().padding(.leading, 52)

                KeepAwakeRow()

                Divider().padding(.leading, 52)

                KeepAwakeScheduleRow()

                Divider().padding(.leading, 52)

                WakeScheduleRow()

                Divider().padding(.leading, 52)

                LidCloseSleepRow()

                Divider().padding(.leading, 52)

                previewRow

                Divider().padding(.leading, 52)

                LargerTextRow()

                Divider().padding(.leading, 52)

                TerminalHooksRow(controller: model.terminalHooks)

                Divider().padding(.leading, 52)

                analyticsRow

                Divider().padding(.leading, 52)

                clientPointerRow

                Divider().padding(.leading, 52)

                captureResolutionRow

                Divider().padding(.leading, 52)

                frameRateRow

                Divider().padding(.leading, 52)

                codecRow

                Divider().padding(.leading, 52)

                portRow

#if DEBUG
                Divider().padding(.leading, 52)

                pushTestRow
#endif

                Divider().padding(.leading, 52)

                CleanupRow()
            }
            .hostPanel()
        }
    }

    /// The build number Sparkle compares against the update feed.
    static var versionText: String {
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return String(localized: "Version \(build)")
    }

#if DEBUG
    /// A notification sent on purpose, to tell never-arrived from never-sent. A developer diagnostic, built out of Release.
    var pushTestRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "bell.badge")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(HostPalette.ink)
                .frame(width: 26, height: 26)

            VStack(alignment: .leading, spacing: 2) {
                Text("Send a test notification")
                    .font(.subheadline.weight(.medium))
                Text(model.pushTestResult ?? "Pushes a banner to the devices this Mac has a token for, over the relay. What this can see is the token and the send; the relay holds the APNs key and answers nothing.")
                    .hostCaption()
            }

            Spacer(minLength: 12)

            Button("Send") { model.sendTestPush() }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
#endif

    /// The snapshot behind the overview is taken every couple of seconds while the window is open; off, that loop does not run.
    var previewRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "rectangle.on.rectangle.slash")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(showsPreview ? HostPalette.ink : HostPalette.muted)
                .frame(width: 26, height: 26)

            VStack(alignment: .leading, spacing: 2) {
                Text("Live preview")
                    .font(.subheadline.weight(.medium))
                Text("Refreshes this window every couple of seconds with what the Mac is showing. Turning it off stops the snapshots altogether. An iPhone that is streaming still sees the screen.")
                    .hostCaption()
            }

            Spacer(minLength: 12)

            Toggle("", isOn: $showsPreview)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                // Accent: an uncoloured switch differs on and off only by knob position.
                .tint(HostPalette.accent)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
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

    /// Informational only: pointer rendering belongs to the client.
    var clientPointerRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "cursorarrow.motionlines")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(HostPalette.success)
                .frame(width: 26, height: 26)

            VStack(alignment: .leading, spacing: 2) {
                Text("Instant pointer")
                    .font(.subheadline.weight(.medium))
                Text("The Mac cursor is hidden from the video. Peering draws it on your iPhone immediately, so it follows your touch without waiting for a frame.")
                    .hostCaption()
            }

            Spacer(minLength: 12)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}
