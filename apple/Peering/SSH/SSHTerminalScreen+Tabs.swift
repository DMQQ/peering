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
            TerminalModeButton(isBrowsing: isBrowsing) { toggleBrowsing() }
                .padding(.top, 11)
                .padding(.trailing, 8)
        }
    }

    var dueTours: [Tour] {
        var due: [Tour] = []
        if !hasSeenTourShell { due.append(.shell) }
        if !hasSeenTourTerminal { due.append(.terminal) }
        return due
    }

    private func chip(_ open: SSHTerminal, isSelected: Bool) -> some View {
        TabChip(
            isSelected: isSelected,
            onSelect: { model.selectedTerminalID = open.id },
            onClose: { model.requestClose(open) },
            // With several shells to the same host, ending one from the toolbar just showed another identical one.
            closeLabel: String(localized: "End \(open.title)")
        ) {
            Circle()
                .fill(statusTint(open))
                .frame(width: 6, height: 6)
        } name: {
            TabName(
                text: open.title,
                isSelected: isSelected,
                colour: isSelected ? ColorPalette.ink : Color.secondary
            )
        }
    }

    private func statusTint(_ open: SSHTerminal) -> Color {
        switch open.phase {
        case .connecting: return ColorPalette.caution
        case .live: return .green
        case .ended: return ColorPalette.danger
        }
    }

    /// A session that has ended takes no input; live controls would write into a dead socket.
    var canType: Bool {
        if case .ended = terminal.phase { return false }
        return true
    }

    private var hairline: some View {
        Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
    }
}
