import PeeringKit
import RemoteCore
import SwiftUI

extension TerminalHubScreen {
    /// A shell an agent was launched in belongs to the Agents page, where it shows in History while it runs: listing it here too made one agent appear in both tabs.
    var shellCards: [TerminalCardDigest] {
        let agentShells = Set(AgentHistory.load().compactMap(\.terminalID))
        return model.terminalCards.filter { !agentShells.contains($0.id) }
    }

    var terminalsSection: some View {
        let shells = shellCards
        return VStack(alignment: .leading, spacing: 12) {
            if shells.isEmpty {
                TerminalEmptyState {
                    path.append(.terminalFolder(nil))
                }
            } else {
                LazyVGrid(columns: hubTileColumns, spacing: 12) {
                    ForEach(shells) { terminalRow($0) }
                }
            }
        }
        .padding(.top, 20)
    }

    private func terminalRow(_ terminal: TerminalCardDigest) -> some View {
        Button {
            model.selectTerminal(terminal.id)
            path.append(.terminal(terminal.id))
        } label: {
            HubTile(id: terminal.id, title: terminal.name) {
                HubTerminalFace(terminal: terminal)
            } mark: {
                Circle()
                    .fill(terminal.isRunning ? ColorPalette.accent : .white.opacity(0.3))
                    .frame(width: 8, height: 8)
            }
        }
        .buttonStyle(RailButtonStyle(scale: 0.97))
        .contextMenu {
            Button("Rename", systemImage: "character.cursor.ibeam") { beginRename(terminal) }
                .menuInk()
            Button("End", systemImage: "xmark", role: .destructive) { pendingEnd = .terminal(terminal.id) }
                .menuDanger()
        } preview: {
            TerminalPeek(terminal: terminal)
        }
        .accessibilityIdentifier("terminal-row")
    }
}
