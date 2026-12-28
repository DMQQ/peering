import PeeringKit
import RemoteCore
import SwiftUI

enum TerminalFlowStep: Hashable {
    case terminal(UUID)
    case chat(UUID)
    case folder(TerminalAgent, String?)
    case terminalFolder(String?)
    case filePreview(String)
}

/// Where the remote screen's navigation stack is: the hub is the first page, and everything the hub opens is a step above it.
enum RemoteRoute: Hashable {
    /// The Mac's picture, with Remote's dock over it. Pushed over the mode picker, which is the stack's root.
    case screen
    case hub
    case step(TerminalFlowStep)
}

/// The hub of terminals and agent chats, and the pages it opens, as pages of the remote screen's own stack so the swipe back works on every one of them.
struct TerminalPanel: View {
    @Environment(SessionModel.self) var model

    @Binding var route: [RemoteRoute]
    /// Nil for the hub itself. A page is built by a panel of its own, because its closures read the environment, which only a view in the hierarchy has.
    var step: TerminalFlowStep?
    /// The hub as the list beside a detail pane: a row replaces the pane's page instead of stacking over it.
    var picksForPane = false

    var path: [TerminalFlowStep] {
        get { route.steps }
        nonmutating set { route = route.withHub(steps: newValue) }
    }

    private var pathBinding: Binding<[TerminalFlowStep]> {
        Binding(get: { path }, set: { proposed in
            path = picksForPane ? SidebarSelection.detailPath(current: path, proposed: proposed) : proposed
        })
    }

    /// Back to the cards the chat opened from.
    private func showChats() {
        if case .chat? = path.last { path.removeLast() }
    }

    var body: some View {
        if let step {
            // Keyed by the step: one can take another's place at the same depth, as a row beside the list does to the pane's page, and without a new identity the page keeps the state of the one before.
            page(for: step).id(step)
        } else {
            hub
        }
    }

    private var hub: some View {
        TerminalHubScreen(path: pathBinding)
            .preferredColorScheme(.dark)
            .onAppear {
                // A shell or chat made while the hub was away was already opened by its maker; do not jump to it.
                model.newTerminalID = nil
                model.newAgentSessionID = nil
            }
    }

    /// Every page but a terminal sits under the stack's navigation bar, which a file the Mac sends must not lie over. A terminal hides that bar and says where its own header ends.
    @ViewBuilder
    func page(for step: TerminalFlowStep) -> some View {
        switch step {
        case .terminal(let id):
            TerminalScreen(terminalID: id)
        case .chat(let id):
            AgentChatScreen(sessionID: id, showChats: showChats)
                // What arrived while the chat was open has been read.
                .onDisappear { ChatBoardLedger.shared.markSeen(id) }
                .reportsBarAbove()
        case .folder(let agent, let directory):
            AgentFolderPicker(
                title: agent.name,
                agentID: agent.id,
                directory: directory
            ) { directory in
                // The picker stays up while the Mac opens the chat, so the way in is one push.
                model.startAgentChat(agentID: agent.id, directory: directory)
            }
            .reportsBarAbove()
        case .filePreview(let file):
            MacFilePreviewScreen(path: file)
                .reportsBarAbove()
        case .terminalFolder(let directory):
            AgentFolderPicker(
                title: String(localized: "New terminal"),
                agentID: "terminal",
                directory: directory
            ) { directory in
                AgentFolderHistory.record(directory: directory, agentID: AgentFolderHistory.terminalAgentID, macName: model.hostName)
                model.createTerminal(inDirectory: directory)
            }
            .reportsBarAbove()
        }
    }
}
