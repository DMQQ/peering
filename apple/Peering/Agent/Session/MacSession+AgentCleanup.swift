import Foundation
import PeeringKit
import RemoteCore

extension MacSession {
    /// Everything held under a chat's id, for a chat the Mac has closed for good.
    /// Not ``resumablePeeks``, which is keyed by the CLI's conversation and not by the chat. The spending cap goes from this mirror only: the stored one is pruned by the next listing. See ``sendAwayControls(for:)``.
    func forgetAgentChat(_ id: UUID) {
        agentChatsSeenBusy.remove(id)
        agentSpendingCaps[id] = nil
        hostAgentQueues[id] = nil
        agentHistoryRequests.forget(id)
        agentPauses.forget(id)
        agentChanges[id] = nil
        agentChangesLoading.remove(id)
        agentChangesAskedAt[id] = nil
        agentGitBusy[id] = nil
        agentGitResults[id] = nil
        agentGitHub[id] = nil
        agentGitHubBusy[id] = nil
        agentGitHubResults[id] = nil
        agentChatNames.forget(id)
    }

    /// The answers to these were coming on the connection that has ended. Left set, they keep commit, push and the GitHub actions disabled until the session object is replaced.
    func forgetUnansweredAgentRequests() {
        // The stamp goes too: it would call an ask that was never answered a recent report.
        for id in agentChangesLoading { agentChangesAskedAt[id] = nil }
        agentChangesLoading.removeAll()
        agentGitBusy.removeAll()
        agentGitHubBusy.removeAll()
        agentRoutinesAwaiting = false
        agentPicker.isLoading = false
        agentPicker.waitingNote = nil
    }
}
