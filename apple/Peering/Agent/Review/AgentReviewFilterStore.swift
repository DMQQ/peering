import Foundation
import PeeringKit
import Observation
import OSLog

private let filterLog = Logger(subsystem: "pl.dmq.peering", category: "agent-review")

/// The one saved filter, read by To review and by every chat's Changes screen.
@MainActor @Observable
final class AgentReviewFilterStore {
    static let shared = AgentReviewFilterStore()

    var filter: AgentReviewFilter {
        didSet { if filter != oldValue { save() } }
    }

    private init() {
        filter = .load()
    }

    private func save() {
        do {
            try filter.save()
        } catch {
            filterLog.error("Could not save review filter: \(error.localizedDescription, privacy: .public)")
        }
    }
}
