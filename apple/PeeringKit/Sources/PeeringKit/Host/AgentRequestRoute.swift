import Foundation
import RemoteCore

/// Which part of the Mac answers a request from the phone's agent companion, with the request narrowed to what that part can be asked.
///
/// The one statement of who answers what: no switch here has a `default`, so a request added to the wire does not compile until it is given an owner, and each part switches over its own narrower requests instead of naming some and dropping the rest.
public enum AgentRequestRoute: Sendable, Equatable {
    /// Answered by the session manager, on the queue the request arrived on.
    case chats(ChatRequest)
    /// The session manager's too: what the person set up for the time they are away.
    case away(AwayRequest)
    /// Handed to the routine scheduler, which answers on its own queue.
    case routines(RoutineRequest)

    public enum ChatRequest: Sendable, Equatable {
        case list
        case history(sessionID: UUID, since: UInt64)
        case start(agentID: String, directory: String?)
        case prompt(sessionID: UUID, text: String)
        case approval(sessionID: UUID, approvalID: String, decision: AgentApprovalDecision)
        case interrupt(sessionID: UUID)
        case setModel(sessionID: UUID, model: String?)
        case setPermissionMode(sessionID: UUID, mode: AgentPermissionMode)
        case close(sessionID: UUID)
        case browse(path: String?)
        case changes(sessionID: UUID)
        case commit(sessionID: UUID, paths: [String], message: String)
        case push(sessionID: UUID)
        case github(sessionID: UUID)
        case githubAction(sessionID: UUID, action: AgentGitHubAction)
        case listResumable
        case resume(agentID: String, cliSessionID: String)
        case peekResumable(cliSessionID: String)
        case pause(sessionID: UUID)
        case queue(sessionID: UUID, text: String)
        case unqueue(sessionID: UUID, index: Int, text: String)
    }

    public enum AwayRequest: Sendable, Equatable {
        case setAlertPreference(decisionsOnly: Bool)
        case setSpendingCap(sessionID: UUID, cap: AgentSpendingCap?)
        case releaseHeld(sessionID: UUID)
        case approvePlan(sessionID: UUID, approvalID: String, acceptEditsForTurn: Bool)
    }

    public enum RoutineRequest: Sendable, Equatable {
        case list
        case save(AgentRoutine)
        case delete(id: UUID)
        case runNow(id: UUID)
    }

    public init(_ request: AgentRequest) {
        switch request {
        case .list: self = .chats(.list)
        case .history(let id, let since): self = .chats(.history(sessionID: id, since: since))
        case .start(let agentID, let directory): self = .chats(.start(agentID: agentID, directory: directory))
        case .prompt(let id, let text): self = .chats(.prompt(sessionID: id, text: text))
        case .approval(let id, let approvalID, let decision):
            self = .chats(.approval(sessionID: id, approvalID: approvalID, decision: decision))
        case .interrupt(let id): self = .chats(.interrupt(sessionID: id))
        case .setModel(let id, let model): self = .chats(.setModel(sessionID: id, model: model))
        case .setPermissionMode(let id, let mode): self = .chats(.setPermissionMode(sessionID: id, mode: mode))
        case .close(let id): self = .chats(.close(sessionID: id))
        case .browse(let path): self = .chats(.browse(path: path))
        case .changes(let id): self = .chats(.changes(sessionID: id))
        case .commit(let id, let paths, let message): self = .chats(.commit(sessionID: id, paths: paths, message: message))
        case .push(let id): self = .chats(.push(sessionID: id))
        case .github(let id): self = .chats(.github(sessionID: id))
        case .githubAction(let id, let action): self = .chats(.githubAction(sessionID: id, action: action))
        case .listResumable: self = .chats(.listResumable)
        case .resume(let agentID, let cliSessionID): self = .chats(.resume(agentID: agentID, cliSessionID: cliSessionID))
        case .peekResumable(let cliSessionID): self = .chats(.peekResumable(cliSessionID: cliSessionID))
        case .pause(let id): self = .chats(.pause(sessionID: id))
        case .queue(let id, let text): self = .chats(.queue(sessionID: id, text: text))
        case .unqueue(let id, let index, let text): self = .chats(.unqueue(sessionID: id, index: index, text: text))
        case .setAlertPreference(let decisionsOnly): self = .away(.setAlertPreference(decisionsOnly: decisionsOnly))
        case .setSpendingCap(let id, let cap): self = .away(.setSpendingCap(sessionID: id, cap: cap))
        case .releaseHeld(let id): self = .away(.releaseHeld(sessionID: id))
        case .approvePlan(let id, let approvalID, let acceptEditsForTurn):
            self = .away(.approvePlan(sessionID: id, approvalID: approvalID, acceptEditsForTurn: acceptEditsForTurn))
        case .listRoutines: self = .routines(.list)
        case .saveRoutine(let routine): self = .routines(.save(routine))
        case .deleteRoutine(let id): self = .routines(.delete(id: id))
        case .runRoutineNow(let id): self = .routines(.runNow(id: id))
        }
    }
}
