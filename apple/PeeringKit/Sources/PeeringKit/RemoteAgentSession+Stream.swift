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
        transcript.apply(event)
        infoState = transcript.state
        failure = nil
        // The CLI naming its model at the start is the same fact as the picker changing it; this is the only path either takes to the screen.
        if case .sessionReady(_, _, let model, _) = event.payload, let model { self.model = model }
        return news
    }

    /// A piece of the conversation that was asked for. One that starts at the first event is the whole of it, so what is held is replaced and not doubled.
    public mutating func receive(replay events: [AgentStreamEvent], truncatedAtFront: Bool) {
        if events.first?.index == 1 { transcript.reset() }
        transcript.apply(events)
        if truncatedAtFront { transcript.markTruncatedAtFront() }
        isLoaded = true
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
