import Foundation
import RemoteCore

extension AgentRoster {
    /// What one of the Mac's agent events asks of the chats. A live event and a replay are not ``Event``s: see ``AgentRoster``.
    public enum Step: Sendable, Equatable {
        case move(Event)
        case stream(chatID: UUID, AgentStreamEvent)
        case replay(chatID: UUID, [AgentStreamEvent], truncatedAtFront: Bool)
    }

    /// Nil for what the chats have no part in: the folder picker, changes, git, GitHub, the Mac's own conversations and routines. Every wire case is spelled out, so a new one does not compile until it is given a home.
    /// - Parameter routinesAwaiting: whether the routines were asked for and not yet answered.
    public static func step(for event: AgentEvent, typedNames: AgentChatNames, routinesAwaiting: Bool) -> Step? {
        switch event {
        case .snapshot(let infos): .move(.listed(infos, typedNames: typedNames.names(of: infos.map(\.id))))
        case .created(let info): .move(.created(info, typedName: typedNames.name(for: info.id)))
        case .stream(let id, let event): .stream(chatID: id, event)
        case .replay(let id, let events, _, let truncatedAtFront): .replay(chatID: id, events, truncatedAtFront: truncatedAtFront)
        case .modelChanged(let id, let model): .move(.modelChanged(id: id, model: model))
        case .usageChanged(let id, let usage): .move(.usageChanged(id: id, usage: usage))
        case .permissionModeChanged(let id, let mode): .move(.permissionModeChanged(id: id, mode: mode))
        case .queueChanged(let id, let prompts): .move(.queueChanged(id: id, prompts: prompts))
        case .closed(let id): .move(.closed(id: id))
        case .failed(let id, let message): .move(.failed(id: id, message: message, routinesAwaiting: routinesAwaiting))
        case .directory, .browseFailure, .browseWaiting, .changes, .gitResult, .github, .githubResult, .resumable,
             .resumablePeek, .routines:
            nil
        }
    }

    /// The whole of a step on a roster held as one value, and what is left to do after it.
    public mutating func take(_ step: Step) -> [Effect] {
        switch step {
        case .move(let event):
            return handle(event)
        case .stream(let id, let event):
            guard let index = sessions.firstIndex(where: { $0.id == id }) else { return [] }
            sessions[index].receive(event)
            // Events on a chat never read are the tail of a conversation, not the conversation: it is loaded when its replay lands.
            return sessions[index].isLoaded ? [] : [.ensureHistory(chatID: id)]
        case .replay(let id, let events, let truncatedAtFront):
            guard let index = sessions.firstIndex(where: { $0.id == id }) else { return [] }
            sessions[index].receive(replay: events, truncatedAtFront: truncatedAtFront)
            historyRequests.markAnswered(id)
            return []
        }
    }
}
