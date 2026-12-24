package pl.dmq.peering.session.agent.github

import pl.dmq.peering.wire.AgentEvent
import pl.dmq.peering.wire.AgentGitHubAction
import pl.dmq.peering.wire.AgentGitHubReport
import pl.dmq.peering.wire.AgentGitHubResult

/** What the phone knows of one chat's branch on GitHub: the last report, the action under way and how the last one went. */
data class AgentGitHubState(
    val report: AgentGitHubReport? = null,
    val busy: AgentGitHubAction? = null,
    val result: AgentGitHubResult? = null,
)

typealias AgentGitHubByChat = Map<String, AgentGitHubState>

/** Folds the computer's answers into the per-chat state. Pure: the caller decides what to send. */
internal object AgentGitHubReducer {
    /** Null when an action is already running for this chat: only one goes at a time. */
    fun asked(all: AgentGitHubByChat, sessionID: String, action: AgentGitHubAction): AgentGitHubByChat? {
        val state = all[sessionID] ?: AgentGitHubState()
        if (state.busy != null) return null
        return all + (sessionID to state.copy(busy = action, result = null))
    }

    /** Null for an event that is not about GitHub. */
    fun onEvent(all: AgentGitHubByChat, event: AgentEvent): AgentGitHubByChat? = when (event) {
        is AgentEvent.GitHub -> all + (event.sessionID to (all[event.sessionID] ?: AgentGitHubState()).copy(report = event.report))
        is AgentEvent.GitHubResult ->
            all + (event.sessionID to (all[event.sessionID] ?: AgentGitHubState()).copy(busy = null, result = event.result))
        else -> null
    }

    /** The computer refused a request about this chat while an action was waiting. */
    fun refused(all: AgentGitHubByChat, sessionID: String, message: String): AgentGitHubByChat? {
        val state = all[sessionID] ?: return null
        val action = state.busy ?: return null
        return all + (sessionID to state.copy(busy = null, result = AgentGitHubResult(action, succeeded = false, message = message)))
    }
}
