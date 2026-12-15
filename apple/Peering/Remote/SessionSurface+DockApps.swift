import PeeringKit
import RemoteCore
import SwiftUI

extension SessionSurface {
    /// The Mac's own Dock, then what else is running, as the dock's first pages. Pages of the dock's width, like the rest of it.
    func dockAppSheets(columns: Int) -> [DockSheet] {
        guard let catalog = model.catalog else { return [] }
        let rows = DockApplicationOrder.rows(
            dock: catalog.dockBundleIdentifiers ?? [],
            running: catalog.applications.map(DockAppSource.init),
            installed: catalog.installedApplications.map(DockAppSource.init),
            runningBundles: Set(catalog.runningBundleIdentifiers ?? []),
            bundleIdentifier: \.bundleIdentifier
        )
        let apps = rows.compactMap { row -> DockApp? in
            guard let bundle = row.app.bundleIdentifier else { return nil }
            return DockApp(bundleIdentifier: bundle, title: row.app.title, icon: row.app.icon, isRunning: row.isRunning)
        }
        return Array(apps.prefix(Self.dockAppLimit)).chunked(into: columns).enumerated().map { index, chunk in
            DockSheet(id: "apps-\(index)", controls: [], edits: [], apps: chunk)
        }
    }

    private static var dockAppLimit: Int { 36 }

    func dockAppButton(_ app: DockApp) -> some View {
        let isOnScreen = activeApplicationBundleID == app.bundleIdentifier
        return Button {
            // A second tap on the app already in view gives the whole screen back: a single app's window is hard to get out of otherwise.
            if isOnScreen, let display = model.catalog?.displays.first {
                withAnimation(Motion.settle) { model.selectSource(display.source) }
            } else {
                model.send(.launchApplication(bundleIdentifier: app.bundleIdentifier))
            }
        } label: {
            VStack(spacing: 3) {
                ApplicationIcon(data: app.icon, fallback: "app", size: 40, showsTile: false)
                    .overlay {
                        RoundedRectangle(cornerRadius: 40 * (11.0 / 42.0), style: .continuous)
                            .strokeBorder(isOnScreen ? ColorPalette.accent : .clear, lineWidth: 2)
                    }
                Circle()
                    .fill(.white.opacity(0.75))
                    .frame(width: 4, height: 4)
                    .opacity(app.isRunning ? 1 : 0)
            }
            .frame(maxWidth: .infinity, minHeight: ChromeMetrics.buttonHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(RailButtonStyle(scale: 0.9, haptic: true))
        .accessibilityLabel(app.title)
        .accessibilityValue(app.isRunning ? Text("Open") : Text(verbatim: ""))
    }
}

/// The two kinds of app descriptor the catalogue carries, read the same way.
struct DockAppSource: Sendable {
    let bundleIdentifier: String?
    let title: String
    let icon: Data?

    init(_ source: CaptureSourceDescriptor) {
        bundleIdentifier = source.bundleIdentifier
        title = source.title
        icon = source.iconPNGData
    }

    init(_ installed: InstalledApplicationDescriptor) {
        bundleIdentifier = installed.bundleIdentifier
        title = installed.title
        icon = installed.iconPNGData
    }
}
