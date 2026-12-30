import Foundation

/// A card the Mac pushed carries ids and states, not words. The words come from what the app wrote to the App Group store, matched by chat id and by ``HostKey``.
extension SessionActivityState {
    var shownHostID: String? { shownMac?.id }

    var shownFrame: ComputerFrame? { shownMac?.frame }

    private var shownMac: SharedStore.KnownMac? {
        SharedStore.knownMacs.first { hostKey != nil ? HostKey.of($0.id) == hostKey : $0.name == hostName }
    }

    var shownHostName: String {
        if let hostName { return hostName }
        let known = SharedStore.knownMacs.first { hostKey != nil && HostKey.of($0.id) == hostKey }
        return known?.name ?? String(localized: "Mac")
    }
}

extension AgentChatActivityState {
    /// The chat with the words the app knows filled in, and the Mac it runs on found, so the card names the chat and its tap opens it.
    var resolvedChat: AgentChatSnapshot {
        var resolved = chat
        let stored = SharedStore.agentChats.first { $0.id == chat.id }
        if resolved.title.isEmpty { resolved.title = stored?.title ?? "" }
        if resolved.folder.isEmpty { resolved.folder = stored?.folder ?? "" }
        // A card pushed by the Mac carries no words, and what the agent is waiting to do is the point of one that needs an answer.
        if resolved.activity == nil { resolved.activity = stored?.activity }
        if resolved.hostID == nil {
            resolved.hostID = stored?.hostID ?? knownMac?.id
        }
        if resolved.title.isEmpty {
            resolved.title = knownMac?.name ?? String(localized: "Coding agent")
        }
        return resolved
    }

    private var knownMac: SharedStore.KnownMac? {
        guard let hostKey else { return nil }
        return SharedStore.knownMacs.first { HostKey.of($0.id) == hostKey }
    }
}

extension AgentChatSnapshot {
    /// The line the card quotes under its header: what is being asked while it waits, what the agent is doing while it works, how it ended once it has.
    var quote: String? {
        switch state {
        case .needsYou: ask
        case .working, .finished: activity.flatMap { $0.isEmpty ? nil : $0 }
        case .failed: nil
        }
    }

    /// What the agent is waiting to do, from the line the app writes ("Waiting to run npm test"), as the thing to approve.
    var ask: String? {
        guard state == .needsYou, let activity, !activity.isEmpty else { return nil }
        let prefix = "Waiting to "
        let action = activity.hasPrefix(prefix) ? String(activity.dropFirst(prefix.count)) : activity
        return action.prefix(1).uppercased() + action.dropFirst()
    }
}
