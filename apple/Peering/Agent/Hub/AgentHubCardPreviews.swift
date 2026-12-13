#if DEBUG
import PeeringKit
import SwiftUI

#Preview("Idle, nothing running") {
    AgentHubCard(
        agent: TerminalAgent.all[0],
        status: AgentCardStatus(lastUsed: "Yesterday"),
        index: 0,
        isSelected: false
    ) {}
    .darkPreviewCanvas()
}

#Preview("Working, one needs you") {
    AgentHubCard(
        agent: TerminalAgent.all[1],
        status: AgentCardStatus(working: 2, needsYou: 1, chats: 3, lastUsed: "2 min ago"),
        index: 1,
        isSelected: true
    ) {}
    .darkPreviewCanvas()
}

#Preview("Long name, no chats yet") {
    AgentHubCard(
        agent: TerminalAgent.all[4],
        status: AgentCardStatus(lastUsed: "Never"),
        index: 2,
        isSelected: false
    ) {}
    .darkPreviewCanvas()
}

#Preview("Dock on the chat tab") {
    HubDock(
        tab: .agents,
        agent: TerminalAgent.all[0],
        agentCount: 3,
        openPicker: {},
        canChat: true,
        chat: {},
        terminal: {},
        files: {},
        newTerminal: {}
    )
    .darkPreviewCanvas()
}

#Preview("Dock on the terminal tab, no agent picked") {
    HubDock(
        tab: .terminals,
        agent: nil,
        agentCount: 0,
        openPicker: {},
        canChat: false,
        chat: {},
        terminal: {},
        files: {},
        newTerminal: {}
    )
    .darkPreviewCanvas()
}
#endif
