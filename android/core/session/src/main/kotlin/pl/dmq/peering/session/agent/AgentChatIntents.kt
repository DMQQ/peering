package pl.dmq.peering.session.agent

import pl.dmq.peering.wire.AgentRequest
import pl.dmq.peering.wire.AgentSessionState

/** What the user asks for in a chat. Each returns the next state and the requests that go to the Mac. */
internal object AgentChatIntents {
    fun select(state: AgentChatState, sessionID: String): AgentChatStep {
        val session = state.session(sessionID) ?: return AgentChatStep(state)
        val selected = state.copy(selectedSessionID = sessionID)
        if (session.historyLoaded || session.historyRequested) return AgentChatStep(selected)
        val (asked, request) = session.askHistory()
        return AgentChatStep(selected.replacingSession(asked), listOf(request))
    }

    /** Blank text is dropped. The computer decides whether it goes now or waits, and keeps it through a closed app. */
    fun prompt(state: AgentChatState, text: String): AgentChatStep {
        val session = state.selected ?: return AgentChatStep(state)
        val trimmed = text.trim()
        if (trimmed.isEmpty()) return AgentChatStep(state)
        if (!PromptLimit.fits(session.id, trimmed)) {
            return AgentChatStep(state.replacingSession(session.copy(promptTooLong = true)))
        }
        val busy = session.state == AgentSessionState.WORKING || session.state == AgentSessionState.AWAITING_APPROVAL
        val cleared = session.copy(failure = null, promptTooLong = false)
        val next = if (busy) cleared else cleared.markWorking()
        return AgentChatStep(state.replacingSession(next), listOf(AgentRequest.Queue(session.id, trimmed)))
    }

    /** Gone from the list at once; the computer's next list is the truth either way. */
    fun unqueue(state: AgentChatState, sessionID: String, index: Int): AgentChatStep {
        val session = state.session(sessionID) ?: return AgentChatStep(state)
        val text = session.queue.getOrNull(index) ?: return AgentChatStep(state)
        val next = session.copy(queue = session.queue.filterIndexed { offset, _ -> offset != index })
        return AgentChatStep(state.replacingSession(next), listOf(AgentRequest.Unqueue(sessionID, index, text)))
    }

    /** Only an ask still pending on the Mac is answered; an answer for any other id is dropped. */
    fun approve(state: AgentChatState, approvalID: String, answer: ApprovalAnswer): AgentChatStep {
        val session = state.selected ?: return AgentChatStep(state)
        val request = answerRequest(session.id, state.openApprovals, approvalID, answer)
            ?: return AgentChatStep(state)
        return AgentChatStep(state, listOf(request))
    }
}
