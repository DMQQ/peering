import Foundation

/// The chat order a person chose in the tab grid, kept across launches.
enum AgentTabOrderStore {
    private static let key = "agentTabOrder"

    static func load() -> [UUID] {
        (UserDefaults.standard.stringArray(forKey: key) ?? []).compactMap(UUID.init(uuidString:))
    }

    static func save(_ order: [UUID]) {
        UserDefaults.standard.set(order.map(\.uuidString), forKey: key)
    }
}
