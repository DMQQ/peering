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
        let size = max(1, max(columns, Self.dockAppsColumns) - Self.dockAppsFixedCells)
        let apps = dockApps(usage: usage, limit: size)
        guard !dockPins.isEmpty else { return apps.isEmpty ? [] : [DockSheet(id: "apps", apps: apps)] }
        // The person's own choice, in their order, over as many pages as it needs.
        return DockPaging.pages(of: apps, size: size).enumerated().map { DockSheet(id: "apps-\($0)", apps: $1) }
    }

    /// Every app the docks offer, for the landscape rail, which scrolls where the row pages. In the cache's one slot under a column count no row has: the two docks are never on screen together.
    var dockRailApps: [DockApp] {
        let usage = model.currentHostID.map { ApplicationUsage(hostID: $0).counts } ?? [:]
        let key = DockAppSheetCache.Key(catalog: model.catalog, layout: storedDockLayout, usage: usage, columns: 0)
        return DockAppSheetCache.sheets(for: key) { [DockSheet(id: "rail", apps: dockApps(usage: usage, limit: nil))] }.flatMap(\.apps)
    }

    private var dockPins: [String] {
        model.currentHostID.map { dockLayout.pins(host: $0).map(\.bundleIdentifier) } ?? []
    }

    /// The Mac's apps as both docks list them: the person's pins if they set any, otherwise what is open and then what they open most. `limit` is the row's room; the rail takes them all.
    private func dockApps(usage: [String: Int], limit: Int?) -> [DockApp] {
        guard let catalog = model.catalog else { return [] }
        let rows = DockApplicationOrder.rows(
            dock: catalog.dockBundleIdentifiers ?? [],
            running: catalog.applications.map(DockAppSource.init),
            installed: catalog.installedApplications.map(DockAppSource.init),
            runningBundles: Set(catalog.runningBundleIdentifiers ?? []),
            bundleIdentifier: \.bundleIdentifier
        )
        return DockApplicationOrder.shown(from: rows, pinned: dockPins, usage: usage, limit: limit, bundleIdentifier: \.bundleIdentifier).compactMap(dockApp)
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

    /// One button for both docks. `axis` is the way the dock runs: it lays the label out and says which way the held icon's card stands off it.
    func dockAppButton(_ app: DockApp, axis: Axis = .horizontal) -> some View {
        let isOnScreen = model.requestedApplicationBundleID == app.bundleIdentifier
        let isLaunching = model.isLaunching(app.bundleIdentifier)
        let windowCount = axis == .vertical ? model.catalog?.windows(ofApplication: app.bundleIdentifier).count ?? 0 : 0
        return Button {
            // The finger lifting after a hold is not a tap.
            guard dockWindowsApp != app.bundleIdentifier else { return }
            guard model.catalog?.offersWindowChoice(application: app.bundleIdentifier) != true else {
                dockTappedApp = app.bundleIdentifier
                return
            }
            withAnimation(Motion.settle) { model.toggleApplication(app.bundleIdentifier) }
        } label: {
            DockAppLabel(app: app, isOnScreen: isOnScreen, isLaunching: isLaunching, axis: axis, windowCount: windowCount)
        }
        .buttonStyle(RailButtonStyle(scale: 0.9, haptic: true))
        .disabled(isLaunching && !isOnScreen)
        // One anchor for both docks: only one is on screen, and it is the icon's middle along that dock.
        .modifier(DockAppWindows(app: app, shownApp: $dockWindowsApp, anchor: $dockWindowsAnchorX, tappedApp: $dockTappedApp, axis: axis))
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
