import PeeringKit
import RemoteCore
import SwiftUI

/// The Mac's apps, ticked for the ones that go in the dock. The list is the Mac's, so it needs a connection.
struct DockAppPickerScreen: View {
    let hostID: String

    @Environment(SessionModel.self) private var model
    @AppStorage(DockLayout.storageKey) private var stored = ""
    @State private var query = ""

    private var apps: [DockLayout.PinnedApp] {
        guard let catalog = model.currentHostID == hostID ? model.catalog : nil else { return [] }
        let all = catalog.applications.compactMap { source in
            source.bundleIdentifier.map { DockLayout.PinnedApp(bundleIdentifier: $0, title: source.title) }
        } + catalog.installedApplications.map { DockLayout.PinnedApp(bundleIdentifier: $0.bundleIdentifier, title: $0.title) }
        var seen = Set<String>()
        return all
            .filter { seen.insert($0.bundleIdentifier).inserted && (query.isEmpty || $0.title.localizedStandardContains(query)) }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    var body: some View {
        let layout = DockLayout(stored: stored)
        let picked = Set(layout.pins(host: hostID).map(\.bundleIdentifier))
        List(apps) { app in
            Button {
                var next = layout
                next.togglePin(app, host: hostID)
                stored = next.stored
            } label: {
                HStack {
                    Text(verbatim: app.title).foregroundStyle(ColorPalette.ink)
                    Spacer()
                    if picked.contains(app.bundleIdentifier) {
                        Image(systemName: "checkmark").foregroundStyle(ColorPalette.accent)
                    }
                }
            }
            .accessibilityAddTraits(picked.contains(app.bundleIdentifier) ? .isSelected : [])
        }
        .overlay {
            if apps.isEmpty, query.isEmpty {
                ContentUnavailableView(String(localized: "Connect to a Mac to choose apps."), systemImage: "desktopcomputer")
            }
        }
        .searchable(text: $query)
        .navigationTitle(String(localized: "Choose apps"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
