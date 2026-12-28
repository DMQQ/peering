import Foundation
import RemoteCore

/// The chats one Mac has told this phone of, which is in front, what waits behind each and which have been asked for their conversation. What the Mac says about a chat moves it here and comes back as what is left to do.
///
/// Not `Sendable`: a ``RemoteAgentSession`` is not declared so. A stream event and a replay are not events here, because they are applied in place on the chat (``RemoteAgentSession/receive(_:)``) and a roster copied for each would copy that chat's whole conversation with it.
public struct AgentRoster {
    public var sessions: [RemoteAgentSession]
    public var selectedID: UUID?
    /// The chat the last start was answered with, left for the panel to take.
    public var newID: UUID?
    /// False until the Mac's first listing, so an empty list can be told from one not yet sent.
    public var hasListing: Bool
    /// The messages waiting behind each chat's running turn, as the Mac last listed them.
    public var queues: [UUID: [String]]
    public var historyRequests: AgentHistoryRequests

    public init(
        sessions: [RemoteAgentSession] = [], selectedID: UUID? = nil, newID: UUID? = nil, hasListing: Bool = false,
        queues: [UUID: [String]] = [:], historyRequests: AgentHistoryRequests = AgentHistoryRequests()
    ) {
        self.sessions = sessions
        self.selectedID = selectedID
        self.newID = newID
        self.hasListing = hasListing
        self.queues = queues
        self.historyRequests = historyRequests
    }

    public enum Event: Sendable, Equatable {
        /// The Mac's whole list. `typedNames` are the names typed on this phone, which a chat is shown under in place of the Mac's title.
        case listed([AgentSessionInfo], typedNames: [UUID: String])
        case created(AgentSessionInfo, typedName: String?)
        /// `nil` is the CLI's own default.
        case modelChanged(id: UUID, model: String?)
        case usageChanged(id: UUID, usage: AgentUsage)
        case permissionModeChanged(id: UUID, mode: AgentPermissionMode)
        case queueChanged(id: UUID, prompts: [String])
        case closed(id: UUID)
        /// `routinesAwaiting` is whether the routines were asked for and not yet answered: a failure with no chat to show it in is then their answer.
        case failed(id: UUID?, message: String, routinesAwaiting: Bool)
    }

    public enum Effect: Sendable, Equatable {
        /// Drop the typed names of chats the Mac no longer lists.
        case keepNames(only: Set<UUID>)
        /// Ask for the conversation past `since`, whatever was asked before.
        case loadHistory(chatID: UUID, since: UInt64)
        /// Ask for the whole conversation unless it was read or already asked for.
        case ensureHistory(chatID: UUID)
        /// Tell the Mac the alert preference and spending caps, which it does not keep.
        case sendAwayControls(chatIDs: Set<UUID>)
        case warnNearLimit(AgentUsage, chatID: UUID)
        /// Everything held under the chat's id outside this roster.
        case forgetChat(chatID: UUID)
        /// The Mac refused something about this chat, so what its changes screen waited for is not coming.
        case clearPendingChangesWork(chatID: UUID, message: String)
        case failRoutines(message: String)
        /// A line for the session's log, in the Mac's own words.
        case note(String)
    }

    /// The chat an event is news of and nothing more: while the phone does not hold it, the event is nothing at all. Every other event is acted on whoever it names.
    public static func chatRequired(by event: AgentEvent) -> UUID? {
        switch event {
        case .stream(let id, _), .replay(let id, _, _, _), .modelChanged(let id, _), .usageChanged(let id, _),
             .permissionModeChanged(let id, _):
            return id
        case .snapshot, .created, .directory, .browseFailure, .browseWaiting, .changes, .gitResult, .closed, .failed,
             .resumable, .resumablePeek, .queueChanged, .github, .githubResult, .routines:
            return nil
        }
    }
}
