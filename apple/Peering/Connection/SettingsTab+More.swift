import PeeringKit
import MessageUI
import RemoteCore
import SSHCore
import SwiftUI
import UIKit

extension SettingsTab {
#if DEBUG
    /// Behind `#if DEBUG`: not in any build a user receives (`Tools/install-iphone.sh` builds Debug). It changes the app and not the wire: gates read ``StoreManager/access``, which this overrides, while a session still states ``StoreManager/relayPlan`` from the real entitlement, so it cannot be used to spend relay allowance.
    var developerSection: some View {
        Controls.card(
            String(localized: "Developer"),
            footer: String(localized: """
                Changes what this app shows, not what the relay is told: sessions stay metered at \
                whatever this Apple Account pays for.
                """)
        ) {
            Controls.row(String(localized: "Plan override"), systemImage: "hammer") {
                Menu {
                    Button("Off") { model.storeManager.setPlanOverride(nil) }
                    ForEach(RelayPlan.allCases, id: \.self) { plan in
                        Button {
                            model.storeManager.setPlanOverride(plan)
                        } label: {
                            if model.storeManager.planOverride == plan {
                                Label(plan.name, systemImage: "checkmark")
                            } else {
                                Text(plan.name)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(model.storeManager.planOverride?.name ?? String(localized: "Real"))
                            .foregroundStyle(model.storeManager.planOverride == nil ? .secondary : .primary)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .tint(.white.opacity(0.72))
                .font(.subheadline)
                .accessibilityLabel("Plan override")
                .accessibilityValue(model.storeManager.planOverride?.name ?? String(localized: "Real"))
            }

            Controls.divider

            QuicProbeRow(model: model)
        }
    }
#endif

    /// How to get going again and how to tell us when something is wrong: the rows a person reaches for when stuck.
    var helpSection: some View {
        Controls.card(String(localized: "Help")) {
            actionRow(String(localized: "Show introduction again"), systemImage: "rectangle.stack", trailing: "chevron.right") {
                hasSeenWelcome = false
            }

            Controls.divider

            // All five tours reset, with no way to pick: a skipped tip may have been read or dismissed mid-task, and the person who skipped it does not remember which.
            actionRow(String(localized: "Show tips again"), systemImage: "lightbulb", trailing: "chevron.right") {
                Tour.resetAll()
            }

            Controls.divider

            // Diagnostics ride along as an attachment in a draft the user can read; with no Mail account it falls back to a plain `mailto:` link, unattached.
            actionRow(String(localized: "Report an issue"), systemImage: "envelope", trailing: "arrow.up.right") {
                if MFMailComposeViewController.canSendMail() {
                    showingMailComposer = true
                } else {
                    openURL(Self.reportURL)
                }
            }
            .sheet(isPresented: $showingMailComposer) {
                MailComposer(
                    recipient: "support@getpeering.app",
                    subject: String(localized: "Peering issue"),
                    body: Self.reportBody,
                    attachment: (Data(Diagnostics.text(model: model).utf8), "text/plain", "diagnostics.txt"),
                    onFinish: { showingMailComposer = false }
                )
                .ignoresSafeArea()
            }

            Controls.divider

            Button {
                UIPasteboard.general.string = Diagnostics.text(model: model)
                copiedDiagnostics = true
                Task {
                    try? await Task.sleep(for: .seconds(2))
                    copiedDiagnostics = false
                }
            } label: {
                Controls.row(
                    String(localized: "Copy diagnostics"),
                    systemImage: copiedDiagnostics ? "checkmark" : "doc.on.doc"
                ) {
                    Text(copiedDiagnostics ? "Copied" : "")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(copiedDiagnostics ? ColorPalette.accent : Color.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(RailButtonStyle(scale: 0.99))
            .foregroundStyle(ColorPalette.ink)

            Controls.divider

            ExportLogsRow(header: { Diagnostics.text(model: model) })
        }
    }

    /// What Peering is and where its other half and its documents live. Links open in the browser, not a web view: a page inside the app would be a second copy of a document that must match the App Store listing's.
    var aboutSection: some View {
        Controls.card(String(localized: "About"), footer: Self.versionLine) {
            // First: the Mac app is a download, so someone setting up another machine has to come back here for it.
            externalLink(String(localized: "Peering for Mac"), systemImage: "arrow.down.circle", to: PeeringSite.download)

            Controls.divider

            externalLink(String(localized: "Source code on GitHub", table: "Chrome"), systemImage: "chevron.left.forwardslash.chevron.right", to: PeeringSite.source)

            Controls.divider

            externalLink(String(localized: "Privacy policy"), systemImage: "hand.raised", to: PeeringSite.privacy)

            Controls.divider

            externalLink(String(localized: "Terms of use"), systemImage: "doc.text", to: PeeringSite.terms)
        }
    }

    private func externalLink(_ title: String, systemImage: String, to url: URL) -> some View {
        Link(destination: url) {
            Controls.row(title, systemImage: systemImage) {
                Image(systemName: "arrow.up.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RailButtonStyle(scale: 0.99))
        .foregroundStyle(ColorPalette.ink)
    }

    private func actionRow(_ title: String, systemImage: String, trailing: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Controls.row(title, systemImage: systemImage) {
                Image(systemName: trailing)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RailButtonStyle(scale: 0.99))
        .foregroundStyle(ColorPalette.ink)
    }

    private static var versionLine: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "unknown"
        let build = info?["CFBundleVersion"] as? String ?? "unknown"
        return String(localized: "Version \(version) (\(build))")
    }

    /// The app version and iOS release are the first things anyone has to ask for. The device ID, plan and path live in the ``Diagnostics`` attachment, not here.
    private static var reportBody: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "unknown"
        let build = info?["CFBundleVersion"] as? String ?? "unknown"

        return """
            What happened:


            What I expected:


            Peering \(version) (\(build))
            \(ProcessInfo.processInfo.operatingSystemVersionString)
            """
    }

    /// The fallback when no Mail account is configured: `mailto:` has no attachment, so the "Copy diagnostics" row fills that gap by hand.
    private static var reportURL: URL {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = "support@getpeering.app"
        components.queryItems = [
            URLQueryItem(name: "subject", value: String(localized: "Peering issue")),
            URLQueryItem(name: "body", value: reportBody),
        ]
        return components.url ?? URL(string: "mailto:support@getpeering.app")!
    }

    func commitDeviceName() {
        let trimmed = deviceNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            deviceNameDraft = model.device.name
            return
        }
        model.setDeviceName(trimmed)
        deviceNameDraft = model.device.name
    }
}
