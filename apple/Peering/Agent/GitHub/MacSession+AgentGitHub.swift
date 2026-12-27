import Foundation
import RemoteCore

extension MacSession {
    func loadAgentGitHub(_ id: UUID) {
        wire?.sendAgent(.github(sessionID: id))
    }

    func performAgentGitHub(_ action: AgentGitHubAction, for id: UUID) {
        guard agentGitHubBusy[id] == nil else { return }
        // Busy only once the request has left, for the reason in `sendGit`.
        guard wire?.sendAgent(.githubAction(sessionID: id, action: action)) == true else {
            agentGitHubResults[id] = AgentGitHubResult(action: action, succeeded: false, message: notConnectedText)
            return
        }
        agentGitHubBusy[id] = action
        agentGitHubResults[id] = nil
    }
}

extension SessionModel {
    func agentGitHub(for id: UUID) -> AgentGitHubReport? { activeSession?.agentGitHub[id] }

    func agentGitHubBusy(for id: UUID) -> AgentGitHubAction? { activeSession?.agentGitHubBusy[id] }

    func agentGitHubResult(for id: UUID) -> AgentGitHubResult? { activeSession?.agentGitHubResults[id] }

    func loadAgentGitHub(_ id: UUID) { activeSession?.loadAgentGitHub(id) }

    func performAgentGitHub(_ action: AgentGitHubAction, for id: UUID) { activeSession?.performAgentGitHub(action, for: id) }
}
