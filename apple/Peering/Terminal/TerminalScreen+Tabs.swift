import PeeringKit
import RemoteCore
import SSHCore
import SwiftUI

extension TerminalScreen {
    var tabStrip: some View {
        TabStrip(items: model.terminals, selection: currentID) { terminal, isSelected in
            chip(terminal, isSelected: isSelected)
        } accessory: {
            EmptyView()
        }
    }

    func chip(_ terminal: RemoteTerminal, isSelected: Bool) -> some View {
        let state = terminal.state
        return TabChip(
            isSelected: isSelected,
            onSelect: { withAnimation(Motion.tap) { currentID = terminal.id } },
            onClose: { requestClose(terminal) },
            // The cross is on the tab, as in the SSH terminal: a fixed close button closed the selected tab, not the one being pointed at.
            closeLabel: String(localized: "End \(terminal.name)")
        ) {
            mark(for: state)
        } name: {
            TabName(
                text: terminal.name,
                isSelected: isSelected,
                colour: nameColour(for: state, isSelected: isSelected)
            )
        }
        // Simultaneous rather than counted taps: a counted single tap waits out the double-tap window.
        .simultaneousGesture(TapGesture(count: 2).onEnded { beginRename(terminal) })
        .contextMenu {
            Button("Rename", systemImage: "character.cursor.ibeam") { beginRename(terminal) }
                .menuInk()
            Button("End", systemImage: "xmark", role: .destructive) { requestClose(terminal) }
                .menuDanger()
        }
    }

    func beginRename(_ terminal: RemoteTerminal) {
        renameText = terminal.name
        renamingID = terminal.id
    }

    @ViewBuilder
    func mark(for state: TerminalState) -> some View {
        switch state {
        case .starting:
            ProgressView()
                .controlSize(.mini)
                .tint(.secondary)
        case .attention(let kind):
            Image(systemName: kind == .password ? "lock.fill" : "questionmark.circle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(ColorPalette.accent)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(ColorPalette.danger)
        case .running:
            Image(systemName: "terminal")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
        case .stopped:
            Image(systemName: "terminal")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(ColorPalette.ink.opacity(0.3))
        }
    }

    /// A state's tint wins over selection, so a terminal wanting a password is found at a glance.
    func nameColour(for state: TerminalState, isSelected: Bool) -> Color {
        if let tint = state.tint { return tint }
        if state == .stopped { return ColorPalette.ink.opacity(0.3) }
        return isSelected ? ColorPalette.ink : Color.secondary
    }
}

extension TerminalState {
    /// A tab is 12 points of monospaced text among near-identical ones, so states that ask for something need hue to be findable; the rest stay grey.
    var tint: Color? {
        switch self {
        case .attention: return ColorPalette.accent
        case .failed: return ColorPalette.danger
        case .starting, .running, .stopped: return nil
        }
    }
}
