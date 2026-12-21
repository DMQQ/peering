import AppKit
import SwiftUI

/// Mandatory first-run setup for the two permissions that make the host functional.
struct PermissionOnboardingView: View {
    @Environment(HostModel.self) private var model

    // The system prompt has its own Settings button, so only a later press opens Settings.
    @State private var askedAccessibility = false
    @State private var askedScreenRecording = false

    private var permissions: Permissions { model.permissions }

    /// One filled button at a time: the step to do next. The second Allow and the relaunch wait behind it as plain buttons.
    private var nextStepIsAccessibility: Bool { !permissions.accessibilityGranted }

    var body: some View {
        ZStack {
            HostPalette.backdrop.ignoresSafeArea()
            HostPalette.stageLight.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 30) {
                    header

                    VStack(spacing: 12) {
                        permissionStep(
                            isNext: nextStepIsAccessibility,
                            title: String(localized: "Accessibility"),
                            detail: String(localized: "Peering uses this to turn gestures and keys from your iPhone into input on this Mac."),
                            consequence: String(localized: "Without it, you can see the Mac but cannot control it."),
                            steps: [
                                String(localized: "Press Allow, then Open System Settings in the prompt."),
                                String(localized: "Switch on Peering in the Accessibility list."),
                                String(localized: "Come back here. This step finishes by itself."),
                            ],
                            symbol: "cursorarrow.click.2",
                            granted: permissions.accessibilityGranted,
                            allow: {
                                if askedAccessibility {
                                    permissions.openAccessibilitySettings()
                                } else {
                                    askedAccessibility = true
                                    permissions.requestAccessibility()
                                }
                            },
                        )

                        permissionStep(
                            isNext: !nextStepIsAccessibility,
                            title: String(localized: "Screen Recording"),
                            detail: String(localized: "Peering uses this to send a live picture of this Mac to your iPhone."),
                            consequence: String(localized: "Without it, your iPhone connects to a black screen."),
                            steps: [
                                String(localized: "Press Allow, then Open System Settings in the prompt."),
                                String(localized: "Switch on Peering in the Screen Recording list."),
                                String(localized: "Press Relaunch Peering so macOS applies it."),
                            ],
                            symbol: "rectangle.dashed.badge.record",
                            granted: permissions.screenRecordingGranted,
                            allow: {
                                if askedScreenRecording {
                                    permissions.openScreenRecordingSettings()
                                } else {
                                    askedScreenRecording = true
                                    permissions.requestScreenRecording()
                                }
                            },
                        )
                    }

                    footer
                }
                .frame(maxWidth: 600)
                .padding(.horizontal, 36)
                .padding(.vertical, 44)
                .frame(maxWidth: .infinity)
            }
        }
        .frame(minWidth: 720, idealWidth: 900, minHeight: 560, idealHeight: 680)
        .onChange(of: permissions.accessibilityGranted) { _, granted in
            Analytics.permissionChanged(.accessibility, granted: granted)
        }
        .onChange(of: permissions.screenRecordingGranted) { _, granted in
            Analytics.permissionChanged(.screenRecording, granted: granted)
        }
        // The Accessibility checkbox takes effect immediately. Poll only that inexpensive API;
        // probing ScreenCaptureKit repeatedly can raise another system permission interaction.
        .task {
            while !Task.isCancelled, !permissions.accessibilityGranted {
                permissions.refreshAccessibility()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private var header: some View {
        VStack(spacing: 16) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 76, height: 76)
                .accessibilityHidden(true)

            VStack(spacing: 8) {
                Text("Let Peering access this Mac")
                    .font(HostDisplayFont.display(34))
                    .tracking(-1)
                    .multilineTextAlignment(.center)

                Text("Two permissions let your iPhone see and control this Mac.")
                    .font(.system(size: 15))
                    .foregroundStyle(HostPalette.muted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 440)
            }
        }
    }

    private func permissionStep(
        isNext: Bool,
        title: String,
        detail: String,
        consequence: String,
        steps: [String],
        symbol: String,
        granted: Bool,
        allow: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 16) {
                Image(systemName: granted ? "checkmark.circle.fill" : symbol)
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(granted ? HostPalette.success : HostPalette.accent)
                    .frame(width: 30, height: 30)
                    .contentTransition(.symbolEffect(.replace))

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 16, weight: .semibold))

                    Text(detail)
                        .hostCaption()

                    Text(consequence)
                        .hostCaption(HostPalette.faint)
                }

                Spacer(minLength: 16)

                if granted {
                    Text("Allowed")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(HostPalette.success)
                        .frame(minHeight: 30)
                } else {
                    allowButton(isNext: isNext, action: allow)
                }
            }
            if isNext, !granted {
                PermissionGuide(
                    steps: steps,
                    reassurance: String(localized: "You can turn this off again any time in System Settings.")
                )
                .padding(.leading, 46)
            }
        }
        .padding(20)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func allowButton(isNext: Bool, action: @escaping () -> Void) -> some View {
        if isNext {
            Button("Allow", action: action).buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
        } else {
            Button("Allow", action: action).buttonStyle(.bordered).buttonBorderShape(.capsule)
        }
    }

    /// Filled only once Screen Recording has been asked for, since that is the moment a relaunch is the next step.
    @ViewBuilder
    private var relaunchButton: some View {
        if askedScreenRecording {
            Button("Relaunch Peering") { permissions.relaunch() }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        } else {
            Button("Relaunch Peering") { permissions.relaunch() }
                .buttonStyle(.bordered)
                .controlSize(.large)
        }
    }

    @ViewBuilder
    private var footer: some View {
        if !permissions.screenRecordingGranted {
            VStack(spacing: 9) {
                relaunchButton

                Text("After allowing Screen Recording in System Settings, relaunch Peering to apply it.")
                    .font(.caption)
                    .foregroundStyle(HostPalette.faint)
                    .multilineTextAlignment(.center)
            }
        } else if !permissions.accessibilityGranted {
            VStack(spacing: 9) {
                Button("Check Accessibility") { permissions.recheckAccessibility() }
                    .controlSize(.large)
                if permissions.accessibilityRecheckFoundDenied {
                    // The tick in System Settings belongs to one signed copy of the app. After the app is replaced by a copy signed differently the box still looks ticked and means nothing.
                    Text("Still not allowed. If Peering is already ticked in Accessibility, select it, remove it with the minus button and add it again.")
                        .font(.caption)
                        .foregroundStyle(HostPalette.caution)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("Peering will continue automatically as soon as both permissions are allowed.")
                    .font(.caption)
                    .foregroundStyle(HostPalette.faint)
            }
        }
    }
}

#Preview {
    PermissionOnboardingView()
        .environment(HostModel())
}
