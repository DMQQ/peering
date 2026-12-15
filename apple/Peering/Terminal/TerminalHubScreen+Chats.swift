import PeeringKit
import RemoteCore
import SwiftUI

extension TerminalHubScreen {
    @ViewBuilder
    var chatsSection: some View {
        let active = model.agentCards.filter { !$0.isPaused }
        if !active.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Controls.sectionLabel("Chats", systemImage: "bubble.left.and.text.bubble.right")
                HubChatGrid(
                    open: { card in
                        model.selectedAgentSessionID = card.id
                        ChatBoardLedger.shared.markSeen(card.id)
                        path.append(.chat(card.id))
                    },
                    newChat: { model.startAgentChat(agentID: $0.agentID, directory: $0.directory) },
                    rename: { beginRename($0) },
                    close: { pendingEnd = .chat($0.id) }
                )
            }
            .padding(.top, 20)
        }
    }
}
