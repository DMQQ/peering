import PeeringKit
import RemoteCore
import SSHCore
import SwiftUI

extension SSHTerminalScreen {
    // MARK: - Tabs

    var tabStrip: some View {
        // The shell this screen is, not the model's current one: each shell has its own screen.
        TabStrip(items: model.openShells, selection: terminal.id) { open, isSelected in
            chip(open, isSelected: isSelected)
        } accessory: {
            EmptyView()
        }
    }

    var dueTours: [Tour] {
        var due: [Tour] = []
        if !hasSeenTourShell { due.append(.shell) }
        if !hasSeenTourTerminal { due.append(.terminal) }
        return due
    }

    /// Marked and animated as the Mac's terminal tabs are.
    private func chip(_ open: SSHTerminal, isSelected: Bool) -> some View {
        TabChip(
            isSelected: isSelected,
            onSelect: { withAnimation(Motion.tap) { model.selectedTerminalID = open.id } },
            onClose: { model.requestClose(open) },
            closeLabel: String(localized: "End \(open.title)")
        ) {
            mark(for: open)
        } name: {
            TabName(text: open.title, isSelected: isSelected, colour: isSelected ? ColorPalette.ink : Color.secondary)
        }
        .contextMenu {
            Button("End", systemImage: "xmark", role: .destructive) { model.requestClose(open) }
                .menuDanger()
        }
    }

    @ViewBuilder
    private func mark(for open: SSHTerminal) -> some View {
        switch open.phase {
        case .connecting:
            ProgressView()
                .controlSize(.mini)
                .tint(.secondary)
        case .live:
            Image(systemName: "terminal")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
        case .ended:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(ColorPalette.danger)
        }
    }

    var canType: Bool {
        if case .ended = terminal.phase { return false }
        return true
    }
}
