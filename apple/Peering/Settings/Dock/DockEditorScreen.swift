import PeeringKit
import RemoteCore
import SwiftUI

/// What the dock holds, in what order, and what is left out.
struct DockEditorScreen: View {
    @Environment(SessionModel.self) private var model
    @AppStorage(DockLayout.storageKey) private var stored = ""
    @State private var addsShortcut = false
    @State private var confirmsReset = false

    private var layout: DockLayout { DockLayout(stored: stored) }
    private var hostID: String? { model.currentHostID ?? model.pairedHostIDs.first }
    private var builtIn: [String] { DockControl.portraitGroups.flatMap { $0 }.map(\.id) }

    var body: some View {
        List {
            buttonsSection
            appsSection
            Section {
                Button("Reset dock", role: .destructive) { confirmsReset = true }
            }
        }
        .confirmationDialog("Reset the dock?", isPresented: $confirmsReset, titleVisibility: .visible) {
            Button("Reset", role: .destructive) { DockLayout.reset() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The button order, hidden buttons, your shortcuts and the chosen apps all go back to the defaults.")
        }
        // Always on: dragging is the point of this screen.
        .environment(\.editMode, .constant(.active))
        .navigationTitle(String(localized: "Dock"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $addsShortcut) {
            ShortcutEditorSheet { label, keyCode, modifiers in
                change { $0.add(label: label, keyCode: keyCode, modifiers: modifiers) }
            }
            .formSheetBackground()
        }
    }

    private var buttonsSection: some View {
        Section {
            ForEach(layout.ordered(builtIn), id: \.self) { id in
                row(id)
                    .deleteDisabled(layout.shortcut(id) == nil)
            }
            .onMove { from, to in
                var ids = layout.ordered(builtIn)
                ids.move(fromOffsets: from, toOffset: to)
                change { $0.reorder(ids) }
            }
            .onDelete { offsets in
                let ids = layout.ordered(builtIn)
                change { layout in offsets.forEach { layout.removeShortcut(ids[$0]) } }
            }
            Button {
                addsShortcut = true
            } label: {
                Label("Add shortcut", systemImage: "plus")
            }
        } header: {
            Text("Buttons")
        }
    }

    private func row(_ id: String) -> some View {
        let control = DockControl(rawValue: id)
        let shortcut = layout.shortcut(id)
        let title = control?.title ?? shortcut?.label ?? id
        return Toggle(isOn: Binding(
            get: { !layout.hidden.contains(id) },
            set: { isShown in change { $0.setShown(isShown, id) } }
        )) {
            Label {
                Text(verbatim: title)
            } icon: {
                Image(systemName: control?.symbol ?? "command")
            }
        }
    }

    private var appsSection: some View {
        Section {
            Toggle("Buttons for the app on screen", isOn: Binding(
                get: { layout.showsAppActions },
                set: { shows in change { $0.showsAppActions = shows } }
            ))
            if let hostID {
                ForEach(layout.pins(host: hostID)) { Text(verbatim: $0.title) }
                    .onMove { from, to in
                        var apps = layout.pins(host: hostID)
                        apps.move(fromOffsets: from, toOffset: to)
                        change { $0.setPins(apps, host: hostID) }
                    }
                    .onDelete { offsets in
                        var apps = layout.pins(host: hostID)
                        apps.remove(atOffsets: offsets)
                        change { $0.setPins(apps, host: hostID) }
                    }
                NavigationLink {
                    DockAppPickerScreen(hostID: hostID)
                } label: {
                    Label("Choose apps", systemImage: "square.grid.2x2")
                }
            }
        } header: {
            Text("Apps on the first page")
        } footer: {
            Text("Without picks, your Mac's Dock and running apps are shown.")
        }
    }

    private func change(_ edit: (inout DockLayout) -> Void) {
        var next = layout
        edit(&next)
        next.save()
    }
}
