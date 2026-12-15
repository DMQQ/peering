import PeeringKit
import RemoteCore
import SwiftUI

extension AgentChatScreen {
    /// The hub's Chats list: stopped chats sit in History there, so they get no tab either. The open one always keeps its tab.
    var tabbedSessions: [RemoteAgentSession] {
        model.agentSessions.filter { $0.id == currentID || !AgentPause.isPaused($0.transcript) }
    }

    func beginRename(_ session: RemoteAgentSession) {
        renameText = session.title
        renamingID = session.id
    }
}

extension AgentChatScreen {
    /// A browser's tab button: the number of open chats in a rounded square, with a blue dot while one of the others needs an answer.
    var switcherButton: some View {
        let othersWait = tabbedSessions.contains { $0.id != currentID && $0.state == .awaitingApproval }
        return Button(action: openSwitcher) {
            Text("\(tabbedSessions.count)")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(ColorPalette.ink)
                .frame(width: 24, height: 24)
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(ColorPalette.ink.opacity(0.85), lineWidth: 1.5))
                .overlay(alignment: .topTrailing) {
                    if othersWait { Circle().fill(ColorPalette.accent).frame(width: 9, height: 9).offset(x: 4, y: -4) }
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("\(tabbedSessions.count) chats open"))
    }

    /// Without the cover's own slide: the cards do the moving, and a slide under them was the bar and the chat shuffling.
    func setSwitcher(_ shown: Bool) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { showsSwitcher = shown }
    }

    func openSwitcher() {
        guard tabbedSessions.count > 1 else { return }
        ChatSnapshots.shared.capture(currentID, keeping: Set(tabbedSessions.map(\.id)))
        setSwitcher(true)
    }

    var switcher: some View {
        let ids = Set(tabbedSessions.map(\.id))
        return AgentChatSwitcher(
            cards: model.agentCards.filter { ids.contains($0.id) },
            current: currentID,
            select: { id in
                currentID = id
                setSwitcher(false)
            },
            rename: { id in
                if let session = tabbedSessions.first(where: { $0.id == id }) {
                    setSwitcher(false)
                    beginRename(session)
                }
            },
            close: { id in pendingClose = tabbedSessions.first { $0.id == id } },
            done: { setSwitcher(false) }
        )
        .transition(.opacity)
    }
}
