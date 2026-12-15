import PeeringKit
import RemoteCore
import SwiftUI

extension AgentChatScreen {
    /// Chats with a card in the grid: the open ones, and always this one.
    var openChatCount: Int {
        model.agentSessions.filter { $0.id == currentID || !AgentPause.isPaused($0.transcript) }.count
    }

    func beginRename(_ session: RemoteAgentSession) {
        renameText = session.title
        renamingID = session.id
    }

    /// A browser's tab button: the number of open chats in a rounded square, with a blue dot while one of the others needs an answer.
    var switcherButton: some View {
        let othersWait = model.agentSessions.contains { $0.id != currentID && $0.state == .awaitingApproval }
        return Button(action: showChats) {
            Text("\(openChatCount)")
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
        .accessibilityLabel(Text("\(openChatCount) chats open"))
    }
}
