import Foundation
import PeeringKit
import RemoteCore

/// One row of the chat list, so the transcript, the queue and the trailing state rows scroll as one followed list.
enum AgentTranscriptEntry: Identifiable {
    enum ID: Hashable {
        case truncated, item(UUID), queued(Int), thinking, failure
    }

    case truncated
    case item(AgentTranscriptItem)
    case queued(offset: Int, text: String, total: Int)
    case thinking
    case failure(String)

    var id: ID {
        switch self {
        case .truncated: .truncated
        case .item(let item): .item(item.id)
        case .queued(let offset, _, _): .queued(offset)
        case .thinking: .thinking
        case .failure: .failure
        }
    }

    var isUserPrompt: Bool {
        if case .item(.user) = self { return true }
        if case .queued = self { return true }
        return false
    }

    static func entries(
        transcript: AgentTranscript,
        queued: [String],
        failure: String?,
        showsWorking: Bool = true
    ) -> [AgentTranscriptEntry] {
        var entries: [AgentTranscriptEntry] = transcript.truncatedAtFront ? [.truncated] : []
        entries += transcript.items.map(AgentTranscriptEntry.item)
        entries += queued.enumerated().map { .queued(offset: $0.offset, text: $0.element, total: queued.count) }
        if transcript.state == .working, showsWorking { entries.append(.thinking) }
        if let failure { entries.append(.failure(failure)) }
        return entries
    }
}
