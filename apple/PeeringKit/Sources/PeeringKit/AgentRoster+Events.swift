import Foundation
import RemoteCore

extension AgentRoster {
    /// Moves the roster and hands back what is left to do, in the order it is to be done.
    public mutating func handle(_ event: Event) -> [Effect] {
        switch event {
        case .listed(let infos, let typedNames): return list(infos, typedNames: typedNames)
        case .created(let info, let typedName): return open(info, typedName: typedName)
        case .modelChanged(let id, let model): return change(id) { $0.model = model }
        case .usageChanged(let id, let usage): return use(usage, in: id)
        case .permissionModeChanged(let id, let mode): return change(id) { $0.permissionMode = mode }
        case .queueChanged(let id, let prompts): return queue(prompts, behind: id)
        case .closed(let id): return close(id)
        case .failed(let id, let message, let routinesAwaiting): return fail(id, saying: message, routinesAwaiting: routinesAwaiting)
        }
    }

    /// The listing says which chats exist, not what was said in them: a conversation already read is kept, and what it missed is asked for.
    private mutating func list(_ infos: [AgentSessionInfo], typedNames: [UUID: String]) -> [Effect] {
        let listed = Set(infos.map(\.id))
        let previous = sessions
        hasListing = true
        queues = [:]
        historyRequests.removeAll()
        sessions = infos.map { info in
            var session = Self.session(from: info, typedName: typedNames[info.id])
            if let known = previous.first(where: { $0.id == info.id }) {
                session.transcript = known.transcript
                session.gap = known.gap
                session.isLoaded = known.isLoaded
            }
            return session
        }
        if selectedID == nil || !sessions.contains(where: { $0.id == selectedID }) {
            selectedID = sessions.first?.id
        }
        var effects: [Effect] = [.keepNames(only: listed)]
        effects += sessions.filter(\.isLoaded).map { .loadHistory(chatID: $0.id, since: $0.historyIndex) }
        // The chat on screen may have asked before this list existed, and that ask went with the rest above.
        if let selectedID { effects.append(.ensureHistory(chatID: selectedID)) }
        effects.append(.sendAwayControls(chatIDs: listed))
        return effects
    }

    private mutating func open(_ info: AgentSessionInfo, typedName: String?) -> [Effect] {
        if let index = index(of: info.id) {
            sessions[index].infoState = info.state
        } else {
            sessions.append(Self.session(from: info, typedName: typedName))
        }
        selectedID = info.id
        newID = info.id
        return [.loadHistory(chatID: info.id, since: 0)]
    }

    private mutating func change(_ id: UUID, _ edit: (inout RemoteAgentSession) -> Void) -> [Effect] {
        if let index = index(of: id) { edit(&sessions[index]) }
        return []
    }

    private mutating func use(_ usage: AgentUsage, in id: UUID) -> [Effect] {
        guard let index = index(of: id) else { return [] }
        sessions[index].usage = usage
        return [.warnNearLimit(usage, chatID: id)]
    }

    private mutating func queue(_ prompts: [String], behind id: UUID) -> [Effect] {
        queues[id] = prompts.isEmpty ? nil : prompts
        return []
    }

    private mutating func close(_ id: UUID) -> [Effect] {
        sessions.removeAll { $0.id == id }
        if selectedID == id { selectedID = sessions.first?.id }
        if newID == id { newID = nil }
        return [.forgetChat(chatID: id)]
    }

    private mutating func fail(_ id: UUID?, saying message: String, routinesAwaiting: Bool) -> [Effect] {
        var effects: [Effect] = []
        if let id { effects.append(.clearPendingChangesWork(chatID: id, message: message)) }
        if let id, let index = index(of: id) {
            sessions[index].failure = message
        } else if routinesAwaiting {
            effects.append(.failRoutines(message: message))
        } else {
            effects.append(.note(message))
        }
        return effects
    }

    /// Every chat built from the Mac's listing comes through here: built straight from the listing, it shows the Mac's title over a name typed on this phone.
    private static func session(from info: AgentSessionInfo, typedName: String?) -> RemoteAgentSession {
        var session = RemoteAgentSession(info)
        if let typedName { session.title = typedName }
        return session
    }

    private func index(of id: UUID) -> Int? {
        sessions.firstIndex { $0.id == id }
    }
}
