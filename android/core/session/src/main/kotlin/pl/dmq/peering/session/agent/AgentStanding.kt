package pl.dmq.peering.session.agent

import pl.dmq.peering.wire.AgentSessionState

/** Where a chat stands, as the widgets and notifications list it: in the order shown first. */
enum class AgentStanding {
    NeedsYou,
    Working,
    Failed,
    Finished,
    ;

    companion object {
        /**
         * Null for a chat that is not listed: a stopped or exited one is in History, and an idle one counts as finished
         * only once this run has watched it work, which [seenBusy] carries between calls.
         */
        fun of(session: AgentChatSession, seenBusy: MutableSet<String>): AgentStanding? {
            if (session.isPaused) return null
            if (session.failure != null) return Failed
            return when (session.state) {
                AgentSessionState.AWAITING_APPROVAL -> NeedsYou.also { seenBusy += session.id }
                AgentSessionState.WORKING -> Working.also { seenBusy += session.id }
                AgentSessionState.FAILED -> Failed
                AgentSessionState.IDLE -> Finished.takeIf { session.id in seenBusy }
                AgentSessionState.EXITED -> null
            }
        }
    }
}
