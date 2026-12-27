import Foundation

/// The names typed onto chats on this phone. The Mac's listing carries only its own title, so a name kept nowhere else is gone at the next listing.
public struct AgentChatNames {
    private static let key = "Peering.agentChatNames"

    private let defaults: UserDefaults
    private let hostKey: String?

    /// Kept per Mac, since each prunes against only its own chats.
    public init(defaults: UserDefaults = .standard, hostKey: String? = nil) {
        self.defaults = defaults
        self.hostKey = hostKey
    }

    private var key: String { hostKey.map { "\(Self.key).\($0)" } ?? Self.key }

    private var stored: [String: String] {
        get { defaults.dictionary(forKey: key) as? [String: String] ?? [:] }
        nonmutating set { defaults.set(newValue, forKey: key) }
    }

    public func name(for id: UUID) -> String? {
        stored[id.uuidString]
    }

    /// What the chat is called here: the name typed on this phone, else the Mac's title.
    public func title(for id: UUID, macTitle: String) -> String {
        name(for: id) ?? macTitle
    }

    /// An empty name takes the typed one away, which gives the chat back the Mac's title.
    public func setName(_ name: String, for id: UUID) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        stored[id.uuidString] = trimmed.isEmpty ? nil : trimmed
    }

    public func forget(_ id: UUID) {
        stored[id.uuidString] = nil
    }

    /// Drops the names of chats this Mac no longer lists.
    public func keep(only ids: Set<UUID>) {
        let listed = Set(ids.map(\.uuidString))
        let names = stored
        let kept = names.filter { listed.contains($0.key) }
        if kept.count != names.count { stored = kept }
    }
}
