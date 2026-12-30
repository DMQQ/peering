#if DEBUG
import PeeringKit
import SwiftUI

#Preview("Every state, long name") {
    AgentPickerCard(agents: TerminalAgent.all, status: { agent in
        switch agent.id {
        case TerminalAgent.all[0].id: AgentCardStatus(working: 2, needsYou: 1, chats: 3, lastUsed: "2 min ago")
        case TerminalAgent.all[1].id: AgentCardStatus(working: 2, chats: 2, lastUsed: "2 min ago")
        case TerminalAgent.all[2].id: AgentCardStatus(chats: 1, lastUsed: "Yesterday")
        default: AgentCardStatus(lastUsed: "Never")
        }
    }, maxHeight: 600) { _ in }
    .darkPreviewCanvas()
}

#Preview("Sideways, too many to fit") {
    AgentPickerCard(agents: TerminalAgent.all, status: { _ in AgentCardStatus(lastUsed: "Never") }, maxHeight: 220) { _ in }
        .darkPreviewCanvas()
}
#endif
