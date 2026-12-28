/// What sending something to a chat finds: a command line tool to use, one to start, or nothing to send to.
///
/// Pure. The manager asks under its lock, and asks again before it puts a new adapter in: a close can land while the adapter is being made.
public enum AgentChatRevival: Sendable, Equatable {
    case useLive
    /// No process, and a new one either resumes the conversation or begins a chat that has not talked yet.
    case start
    case nothing

    /// - Parameters:
    ///   - isHeld: the chat is still in the manager's table. One closed or evicted is not, and a tool started for it would run with nobody left to stop it.
    ///   - namedByCLI: the tool named its session, which is what a new process resumes by.
    public static func decide(isHeld: Bool, adapterLive: Bool, namedByCLI: Bool, hasHistory: Bool) -> AgentChatRevival {
        guard isHeld else { return .nothing }
        if adapterLive { return .useLive }
        // It talked and was never named: a new process would start with no memory of the conversation.
        return namedByCLI || !hasHistory ? .start : .nothing
    }
}
