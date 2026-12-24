import Foundation

/// The folder-browsing scopes each phone has open on the Mac.
public struct BrowseScopes: Sendable {
    private let limit: Int
    private var scopes: [(id: UUID, owner: String)] = []

    public init(limit: Int) {
        self.limit = limit
    }

    /// Drops the owner's oldest scope at the limit: every redial opens a new one, and refusing it
    /// left Files loading for ever.
    public mutating func open(_ id: UUID, for owner: String) {
        scopes.removeAll { $0.id == id }
        scopes.append((id, owner))
        guard scopes.count(where: { $0.owner == owner }) > limit,
              let oldest = scopes.firstIndex(where: { $0.owner == owner })
        else { return }
        scopes.remove(at: oldest)
    }

    public func allows(_ id: UUID, for owner: String) -> Bool {
        scopes.contains { $0.id == id && $0.owner == owner }
    }

    public mutating func close(for owner: String) {
        scopes.removeAll { $0.owner == owner }
    }
}
