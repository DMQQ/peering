import Foundation
import PeeringKit
import RemoteCore

extension MacSession {
    /// Waiting is recorded only for a request that left: nothing answers one that did not, so its mark would never clear.
    func loadAgentChanges(_ id: UUID) {
        guard wire?.sendAgent(.changes(sessionID: id)) == true else { return }
        agentChangesLoading.insert(id)
        agentChangesAskedAt[id] = MonotonicStamp()
    }

    /// Asked ahead of the screen that shows it, so the answer is usually there when the screen opens. Skipped while one is on its way or a recent one is held.
    func prefetchAgentChanges(_ id: UUID, freshFor seconds: TimeInterval = 20) {
        guard !agentChangesLoading.contains(id) else { return }
        if let asked = agentChangesAskedAt[id], asked.isWithin(seconds: seconds) { return }
        loadAgentChanges(id)
    }

    func commitAgentChanges(_ id: UUID, paths: [String], message: String) {
        guard agentGitBusy[id] == nil else { return }
        guard ControlTextPolicy.verdict(forCommitOf: paths, message: message) == .fits else {
            agentGitResults[id] = AgentGitResult(
                operation: .commit,
                succeeded: false,
                message: String(localized: "That commit is too large to send. Choose fewer files or shorten the message.")
            )
            return
        }
        sendGit(.commit, as: .commit(sessionID: id, paths: paths, message: message), for: id)
    }

    func pushAgentChanges(_ id: UUID) {
        guard agentGitBusy[id] == nil else { return }
        sendGit(.push, as: .push(sessionID: id), for: id)
    }

    /// Busy only once the request is on a ready connection: nothing answers one that never left, so its flag would keep commit and push disabled.
    private func sendGit(_ operation: AgentGitOperation, as request: AgentRequest, for id: UUID) {
        guard wire?.sendAgent(request) == true else {
            agentGitResults[id] = AgentGitResult(operation: operation, succeeded: false, message: notConnectedText)
            return
        }
        agentGitBusy[id] = operation
        agentGitResults[id] = nil
    }

    var notConnectedText: String { hostPlatform.adapt(String(localized: "Not connected to the Mac")) }

    /// The Mac refused a request about this chat: stop the waiting, and say why where the person is looking.
    func clearPendingChangesWork(of id: UUID, because message: String) {
        if agentChangesLoading.remove(id) != nil, agentChanges[id] == nil {
            agentChanges[id] = .failure(message)
        }
        if let operation = agentGitBusy.removeValue(forKey: id) {
            agentGitResults[id] = AgentGitResult(operation: operation, succeeded: false, message: message)
        }
        if let action = agentGitHubBusy.removeValue(forKey: id) {
            agentGitHubResults[id] = AgentGitHubResult(action: action, succeeded: false, message: message)
        }
    }
}
