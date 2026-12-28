import Foundation
import PeeringKit

/// The chat order a person chose in the tab grid, kept across launches.
enum AgentTabOrderStore {
    static func load() -> [UUID] {
        (PhoneSlots.agentTabOrder().load().value ?? []).compactMap(UUID.init(uuidString:))
    }

    static func save(_ order: [UUID]) {
        PhoneSlots.agentTabOrder().saveOrLog(order.map(\.uuidString))
    }
}
