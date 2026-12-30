import Foundation
import RemoteCore

extension RemoteAgentSession {
    /// What a live event leaves for whoever tells the person about it.
    public struct StreamNews: Sendable, Equatable {
        /// The conversation's state before the event, which a change worth announcing is measured from.
        public let stateBefore: AgentSessionState
        /// What the chat had failed with. The event clears it, and it is still what an announced failure says.
        public let failureBefore: String?
        /// The approval the event says the Mac has settled. One settled inside a sub-agent is not named.
        public let resolvedApprovalID: String?
    }

    /// One live event, applied in place: see ``AgentRoster``. The listing's state is kept level with the conversation's, and a chat that speaks again is no longer failed.
    @discardableResult
    public mutating func receive(_ event: AgentStreamEvent) -> StreamNews {
        var resolvedApprovalID: String?
        if case .approvalResolved(let approvalID, _) = event.payload { resolvedApprovalID = approvalID }
        let news = StreamNews(stateBefore: transcript.state, failureBefore: failure, resolvedApprovalID: resolvedApprovalID)
        noteGap(before: event)
        transcript.apply(event)
        infoState = transcript.state
        failure = nil
        // The CLI naming its model at the start is the same fact as the picker changing it; this is the only path either takes to the screen.
        if case .sessionReady(_, _, let model, _) = event.payload, let model { self.model = model }
        return news
    }

    /// The last event with nothing missing before it: what history is asked for after.
    var historyIndex: UInt64 { (gap?.before ?? transcript).lastIndex }

    private mutating func noteGap(before event: AgentStreamEvent) {
        if gap != nil {
            gap?.since.append(event)
            if let waiting = gap?.since.count, waiting > AgentStreamGap.maximumWaiting { gap = nil }
        } else if event.index > transcript.lastIndex + 1 {
            gap = AgentStreamGap(before: transcript, since: [event])
        }
    }

    /// A piece of the conversation that was asked for. One that starts at the first event is the whole of it, so what is held is replaced and not doubled.
    /// A long one comes in several, and what was heard live meanwhile stays after them.
    public mutating func receive(replay events: [AgentStreamEvent], truncatedAtFront: Bool) {
        var whole = gap?.before ?? transcript
        if events.first?.index == 1 { whole.reset() }
        whole.apply(events)
        if truncatedAtFront { whole.markTruncatedAtFront() }
        isLoaded = true

        let newer = (gap?.since ?? []).filter { $0.index > whole.lastIndex }
        transcript = whole
        transcript.apply(newer)
        let stillMissing = newer.first.map { $0.index > whole.lastIndex + 1 } ?? false
        gap = stillMissing ? AgentStreamGap(before: whole, since: newer) : nil
    }

    /// The end of a conversation the Mac holds on disk, as a read chat of its own: it is shown like one and is in no list.
    public static func peek(of events: [AgentStreamEvent]) -> RemoteAgentSession {
        var peek = RemoteAgentSession(AgentSessionInfo(
            id: UUID(), agentID: "claude", title: "", directory: "", state: .idle,
            lastIndex: UInt64(events.count), createdAt: .now
        ))
        peek.transcript.apply(events)
        peek.isLoaded = true
        return peek
    }
}
