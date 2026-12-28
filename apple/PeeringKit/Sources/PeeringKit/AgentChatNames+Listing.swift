import Foundation

extension AgentChatNames {
    /// The names typed on this phone for these chats, for a listing to be shown under.
    public func names(of ids: [UUID]) -> [UUID: String] {
        var names: [UUID: String] = [:]
        for id in ids { names[id] = name(for: id) }
        return names
    }
}
