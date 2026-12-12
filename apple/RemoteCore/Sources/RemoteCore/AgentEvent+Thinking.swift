import Foundation

extension AgentEvent {
    /// The event as a client may receive it: without the model's reasoning for one that cannot decode it. Nil when nothing is left to send.
    /// A replay or peek keeps its other events; the gaps in their indices are harmless, since a client only applies an index above its last.
    public func deliverable(readsThinking: Bool) -> AgentEvent? {
        guard !readsThinking else { return self }
        switch self {
        case .stream(_, let event):
            return event.payload.isThinking ? nil : self
        case .replay(let sessionID, let events, let isLast, let truncatedAtFront):
            return .replay(
                sessionID: sessionID,
                events: events.filter { !$0.payload.isThinking },
                isLast: isLast,
                truncatedAtFront: truncatedAtFront
            )
        case .resumablePeek(let cliSessionID, let events):
            return .resumablePeek(cliSessionID: cliSessionID, events: events.filter { !$0.payload.isThinking })
        default:
            return self
        }
    }
}
