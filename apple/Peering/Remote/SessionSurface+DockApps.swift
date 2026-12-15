import PeeringKit
import RemoteCore
import SwiftUI

extension SessionSurface {
    /// The dock's first page: what is open on the Mac and the apps reached for most, then the Apps panel and keyboard.
    /// The apps lead the page; the Apps panel and the keyboard close it.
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
        .contextMenu { dockAppMenu(app) }
        .accessibilityLabel(app.title)
        .accessibilityValue(app.isRunning ? Text("Open") : Text(verbatim: ""))
    }

    /// Minimise and Close act on all of the app's windows, as an app's menu in the Mac's Dock does.
    @ViewBuilder
    private func dockAppMenu(_ app: DockApp) -> some View {
        let windowIDs = (model.catalog?.windows ?? []).compactMap { window -> UInt32? in
            guard window.bundleIdentifier == app.bundleIdentifier, case .window(let id) = window.source else { return nil }
            return id
        }
        Button(String(localized: "New window"), systemImage: "plus.rectangle.on.rectangle") {
            model.send(.openNewWindow(bundleIdentifier: app.bundleIdentifier))
        }
        Button(String(localized: "Open"), systemImage: "arrow.up.forward.app") {
            model.openApplication(app.bundleIdentifier)
        }
        if !windowIDs.isEmpty {
            Button(String(localized: "Minimise"), systemImage: "minus.rectangle") {
                for id in windowIDs { model.send(.performWindowAction(windowID: id, action: .minimize)) }
            }
            Button(String(localized: "Close"), systemImage: "xmark.rectangle", role: .destructive) {
                for id in windowIDs { model.closeWindow(id) }
            }
        }
        if app.isRunning, model.activeSession?.wire?.serverHello?.quitsApplications == true {
            Button(String(localized: "Kill App"), systemImage: "xmark.octagon", role: .destructive) {
                model.send(.quitApplication(bundleIdentifier: app.bundleIdentifier))
            }
        }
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
        apps.map(DockAppCell.app) + [.apps, .keyboard]
    }

    @ViewBuilder
    func dockAppCellView(_ cell: DockAppCell) -> some View {
        switch cell {
        case .apps:
            // The Mac's Dock line between its apps and what follows them.
            sourcesButton.overlay(alignment: .leading) {
                Capsule()
                    .fill(.white.opacity(0.16))
                    .frame(width: 1, height: 26)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        case .keyboard: keysButton
        case .app(let app): dockAppButton(app)
        }
    }
}
