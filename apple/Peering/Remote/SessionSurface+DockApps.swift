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
        let usage = model.currentHostID.map { ApplicationUsage(hostID: $0).counts } ?? [:]
        let key = DockAppSheetCache.Key(catalog: model.catalog, layout: storedDockLayout, usage: usage, columns: columns)
        return DockAppSheetCache.sheets(for: key) { builtDockAppSheets(columns: columns, usage: usage) }
    }

    private func builtDockAppSheets(columns: Int, usage: [String: Int]) -> [DockSheet] {
        guard let catalog = model.catalog else { return [] }
        let rows = DockApplicationOrder.rows(
            dock: catalog.dockBundleIdentifiers ?? [],
            running: catalog.applications.map(DockAppSource.init),
            installed: catalog.installedApplications.map(DockAppSource.init),
            runningBundles: Set(catalog.runningBundleIdentifiers ?? []),
            bundleIdentifier: \.bundleIdentifier
        )
        let pins = model.currentHostID.map { dockLayout.pins(host: $0) } ?? []
        if !pins.isEmpty {
            // The person's own choice, in their order, over as many pages as it needs.
            let chosen = pins.compactMap { pin in rows.first { $0.app.bundleIdentifier == pin.bundleIdentifier } }
            let size = max(1, max(columns, Self.dockAppsColumns) - Self.dockAppsFixedCells)
            return DockPaging.pages(of: chosen.compactMap(dockApp), size: size).enumerated().map { DockSheet(id: "apps-\($0)", apps: $1) }
        }
        let picked = DockApplicationOrder.picks(from: rows, usage: usage, limit: max(0, max(columns, Self.dockAppsColumns) - Self.dockAppsFixedCells), bundleIdentifier: \.bundleIdentifier)
        let apps = picked.compactMap(dockApp)
        return apps.isEmpty ? [] : [DockSheet(id: "apps", apps: apps)]
    }

    private func dockApp(_ row: DockApplicationRow<DockAppSource>) -> DockApp? {
        guard let bundle = row.app.bundleIdentifier else { return nil }
        return DockApp(bundleIdentifier: bundle, title: row.app.title, icon: row.app.icon, isRunning: row.isRunning)
    }

    /// Over the dock, for the app whose icon was held.
    var dockWindowsCard: some View {
        ZStack(alignment: .bottom) {
            // Asked first: building the sheets on every animation frame for a card that is not up cost the pinch.
            if dockWindowsApp != nil, let app = dockSheets.flatMap(\.apps).first(where: { $0.id == dockWindowsApp }) {
                let tip = dockWindowsAnchorX - canvasSize.width / 2 - dockWindowsOffset
                DockAppWindowsPanel(app: app, tipOffset: tip) { dockWindowsApp = nil }
                    // No identity per app: one card slides to the next icon and changes what it holds.
                    .transition(reducesMotion ? .opacity : .scale(scale: 0.92, anchor: UnitPoint(x: 0.5 + tip / DockAppWindowsPanel.width, y: 1)).combined(with: .opacity))
                    .offset(x: dockWindowsOffset)
            }
        }
        .animation(.snappy(duration: 0.22, extraBounce: 0), value: dockWindowsApp)
        .onChange(of: openPanel) { dockWindowsApp = nil }
        .onDisappear { dockWindowsApp = nil }
    }

    /// From the screen's middle towards the held icon, stopping short of the edges.
    private var dockWindowsOffset: CGFloat {
        let room = max(0, (canvasSize.width - DockAppWindowsPanel.width) / 2 - ChromeMetrics.edgeInset)
        return min(max(dockWindowsAnchorX - canvasSize.width / 2, -room), room)
    }

    func dockAppButton(_ app: DockApp) -> some View {
        let isOnScreen = model.requestedApplicationBundleID == app.bundleIdentifier
        let isLaunching = model.isLaunching(app.bundleIdentifier)
        return Button {
            // The finger lifting after a hold is not a tap.
            guard dockWindowsApp != app.bundleIdentifier else { return }
            guard model.catalog?.offersWindowChoice(application: app.bundleIdentifier) != true else {
                dockTappedApp = app.bundleIdentifier
                return
            }
            withAnimation(Motion.settle) { model.toggleApplication(app.bundleIdentifier) }
        } label: {
            VStack(spacing: 3) {
                ApplicationIcon(data: app.icon, fallback: "app", size: 40, showsTile: false)
                    .overlay {
                        RoundedRectangle(cornerRadius: 40 * (11.0 / 42.0), style: .continuous)
                            .strokeBorder(isOnScreen ? ColorPalette.accent : .clear, lineWidth: 3)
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
        .modifier(DockAppWindows(app: app, shownApp: $dockWindowsApp, anchorX: $dockWindowsAnchorX, tappedApp: $dockTappedApp))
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
                    .frame(width: 1, height: ChromeMetrics.dockDividerHeight)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        case .keyboard: keysButton
        case .app(let app): dockAppButton(app)
        }
    }
}
