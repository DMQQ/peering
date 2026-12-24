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
                        if nextStepIsAccessibility {
                            accessibilityStep
                        } else {
                            Label("Accessibility allowed", systemImage: "checkmark.circle.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(HostPalette.success)
                            screenRecordingStep
                        }
                    }
                    .animation(HostMotion.state, value: nextStepIsAccessibility)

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

    private var accessibilityStep: some View {
        permissionStep(
            title: String(localized: "Accessibility"),
            detail: String(localized: "Peering uses this to turn gestures and keys from your iPhone into input on this Mac."),
            steps: [
                String(localized: "Press Allow, then Open System Settings in the prompt."),
                String(localized: "Switch on Peering in the Accessibility list."),
                String(localized: "Come back here. This step finishes by itself."),
            ],
            symbol: "cursorarrow.click.2",
            isPrimary: true,
            allow: {
                if askedAccessibility {
                    permissions.openAccessibilitySettings()
                } else {
                    askedAccessibility = true
                    permissions.requestAccessibility()
                }
            }
        )
    }

    private var screenRecordingStep: some View {
        permissionStep(
            title: String(localized: "Screen Recording"),
            detail: String(localized: "Peering uses this to send a live picture of this Mac to your iPhone."),
            steps: [
                String(localized: "Press Allow, then Open System Settings in the prompt."),
                String(localized: "Switch on Peering in the Screen Recording list."),
                String(localized: "Press Relaunch Peering so macOS applies it."),
            ],
            symbol: "rectangle.dashed.badge.record",
            // Once asked, relaunching is the next thing to do.
            isPrimary: !askedScreenRecording,
            allow: {
                if askedScreenRecording {
                    permissions.openScreenRecordingSettings()
                } else {
                    askedScreenRecording = true
                    permissions.requestScreenRecording()
                }
            }
        )
    }

    private var header: some View {
        VStack(spacing: 16) {
            StepProgressView(step: 1)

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
        title: String,
        detail: String,
        steps: [String],
        symbol: String,
        isPrimary: Bool,
        allow: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 16) {
                Image(systemName: symbol)
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(HostPalette.accent)
                    .frame(width: 30, height: 30)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 16, weight: .semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text(detail)
                        .hostBody()
                }

                Spacer(minLength: 16)

                Button("Allow", action: allow)
                    .buttonStyle(HostButtonStyle(isPrimary: isPrimary))
                    .accessibilityLabel(Text("Allow") + Text(verbatim: " " + title))
            }
            PermissionGuide(
                steps: steps,
                reassurance: String(localized: "You can turn this off again any time in System Settings.")
            )
            .padding(.leading, 46)
        }
        .padding(20)
        .hostPanel()
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var footer: some View {
        if !nextStepIsAccessibility {
            Button("Relaunch Peering") { permissions.relaunch() }
                .buttonStyle(HostButtonStyle(isPrimary: askedScreenRecording))
        } else if askedAccessibility {
            VStack(spacing: 9) {
                Button("Check Accessibility") { permissions.recheckAccessibility() }
                    .buttonStyle(.hostSecondary)
                if permissions.accessibilityRecheckFoundDenied {
                    // The tick in System Settings belongs to one signed copy of the app. After the app is replaced by a copy signed differently the box still looks ticked and means nothing.
                    Text("Still not allowed. If Peering is already ticked in Accessibility, select it, remove it with the minus button and add it again.")
                        .hostCaption(HostPalette.caution)
                        .multilineTextAlignment(.center)
                }
            }
        }
    }
}

#Preview {
    PermissionOnboardingView()
        .environment(HostModel())
}
