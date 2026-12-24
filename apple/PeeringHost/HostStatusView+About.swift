import AppKit
import PeeringKit
import RemoteCore
import SwiftUI

extension HostStatusView {
    var trustNote: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "hand.raised")
                .font(.system(size: 16, weight: .medium))
                .frame(width: 26, height: 26)
                .accessibilityHidden(true)
            Text("A trusted phone can do what you can do here: see and hear this Mac, type and click, open a Terminal and change files. Pair only phones you trust.")
                .hostBody()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    // MARK: - About

    var aboutSection: some View {
        settingsGroup("About") {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(Self.versionText)
                    LabeledContent("Protocol", value: "v\(ProtocolInfo.version)")
                    LabeledContent("Port", value: "\(model.boundPort)")
                    LabeledContent("Device ID", value: model.deviceID)
                }
                .font(.system(size: 13))
                .textSelection(.enabled)

                WrappingRow {
                    Link(destination: Self.reportURL) {
                        Label("Report an issue", systemImage: "envelope")
                    }
                    Link(destination: URL(string: "https://github.com/DMQQ/peering") ?? Self.reportURL) {
                        Label(String(localized: "Source code on GitHub", table: "Links"), systemImage: "arrow.up.right")
                    }
                    HostDiagnosticsRow(model: model)
                    HostExportLogsRow(model: model)
                }
                .buttonStyle(.hostSecondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Shared with the menu bar. Includes only the app version and macOS release, nothing identifying.
    static var reportURL: URL {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "unknown"
        let build = info?["CFBundleVersion"] as? String ?? "unknown"
        // A mailto body is truncated by mail clients, so only the line identifying the last crash goes in.
        let latest = CrashLog.entries(subject: "host").first
        let crash = latest.map { entry in
            """

            Last crash: \(CrashLog.headline(of: entry))
            \(entry.date.formatted(date: .abbreviated, time: .shortened))
            Full reports: ~/Library/Application Support/host/Crashes
            """
        } ?? ""

        let body = """
            What happened:


            What I expected:


            Peering for Mac \(version) (\(build))
            \(ProcessInfo.processInfo.operatingSystemVersionString)\(crash)
            """

        var components = URLComponents()
        components.scheme = "mailto"
        components.path = "support@getpeering.app"
        components.queryItems = [
            URLQueryItem(name: "subject", value: String(localized: "Peering issue (Mac)")),
            URLQueryItem(name: "body", value: body),
        ]
        return components.url ?? URL(string: "mailto:support@getpeering.app")!
    }
}
