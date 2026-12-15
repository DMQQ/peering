import PeeringKit
import RemoteCore
import SwiftUI

extension SessionSurface {
    /// The dock's first page: the Apps panel, what is open on the Mac and then the apps reached for most, and the keyboard.
    /// The Apps panel and the keyboard lead the page; the apps fill the rest.
    static var dockAppsFixedCells: Int { 2 }
    /// Six cells, so four apps, however narrow the phone.
    static var dockAppsColumns: Int { 6 }

    func dockAppSheets(columns: Int) -> [DockSheet] {
        guard let catalog = model.catalog else { return [] }
        let rows = DockApplicationOrder.rows(
            dock: catalog.dockBundleIdentifiers ?? [],
            running: catalog.applications.map(DockAppSource.init),
            installed: catalog.installedApplications.map(DockAppSource.init),
            runningBundles: Set(catalog.runningBundleIdentifiers ?? []),
            bundleIdentifier: \.bundleIdentifier
        )
        let usage = model.currentHostID.map { ApplicationUsage(hostID: $0).counts } ?? [:]
        let picked = DockApplicationOrder.picks(from: rows, usage: usage, limit: max(0, max(columns, Self.dockAppsColumns) - Self.dockAppsFixedCells), bundleIdentifier: \.bundleIdentifier)
        let apps = picked.compactMap { row -> DockApp? in
            guard let bundle = row.app.bundleIdentifier else { return nil }
            return DockApp(bundleIdentifier: bundle, title: row.app.title, icon: row.app.icon, isRunning: row.isRunning)
        }
        return apps.isEmpty ? [] : [DockSheet(id: "apps", controls: [], edits: [], apps: apps)]
    }

    func dockAppButton(_ app: DockApp) -> some View {
        let isOnScreen = activeApplicationBundleID == app.bundleIdentifier
        let isLaunching = model.isLaunching(app.bundleIdentifier)
        return Button {
            // A second tap on the app already in view gives the whole screen back: a single app's window is hard to get out of otherwise.
            if isOnScreen, let display = model.catalog?.displays.first {
                withAnimation(Motion.settle) { model.selectSource(display.source) }
            } else {
                model.openApplication(app.bundleIdentifier)
            }
        } label: {
            VStack(spacing: 3) {
                ApplicationIcon(data: app.icon, fallback: "app", size: 40, showsTile: false)
                    .overlay {
                        RoundedRectangle(cornerRadius: 40 * (11.0 / 42.0), style: .continuous)
                            .strokeBorder(isOnScreen ? ColorPalette.accent : .clear, lineWidth: 2)
                    }
                    .modifier(LaunchSpinner(isLaunching: isLaunching, cornerRadius: 40 * (11.0 / 42.0)))
                Circle()
                    .fill(.white.opacity(0.75))
                    .frame(width: 4, height: 4)
                    .opacity(app.isRunning ? 1 : 0)
            }
            .frame(maxWidth: .infinity, minHeight: ChromeMetrics.buttonHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(RailButtonStyle(scale: 0.9, haptic: true))
        .disabled(isLaunching && !isOnScreen)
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

extension SessionSurface {
    func dockAppCells(_ apps: [DockApp]) -> [DockAppCell] {
        [.apps] + apps.map(DockAppCell.app) + [.keyboard]
    }

    @ViewBuilder
    func dockAppCellView(_ cell: DockAppCell) -> some View {
        switch cell {
        case .apps: sourcesButton
        case .keyboard: keysButton
        case .app(let app): dockAppButton(app)
        }
    }
}
