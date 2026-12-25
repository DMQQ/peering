package pl.dmq.peering.session.agent

import pl.dmq.peering.wire.AgentSessionInfo
import pl.dmq.peering.wire.AgentSessionState

/**
 * One chat as the phone holds it. [historyLoaded] is set once the Mac has replayed the conversation;
 * [historyRequested] is set while a history request is outstanding, so one gap or selection asks once. [renamedTo] is a
 * name this phone gave the chat; it survives the computer's snapshots and is never sent.
 */
data class AgentChatSession(
    val info: AgentSessionInfo,
    val transcript: TranscriptState = TranscriptState(),
    /** Messages the computer holds behind the running turn, in the order they will go. */
    val queue: List<String> = emptyList(),
    val historyLoaded: Boolean = false,
    val historyRequested: Boolean = false,
    val failure: String? = null,
    val renamedTo: String? = null,
    /** The last message was too long to send; the screen says so, since the computer never saw it. */
    val promptTooLong: Boolean = false,
) {
    val id: String get() = info.id

    /** The name typed onto the chat on this phone, else the computer's title. */
    val title: String get() = renamedTo ?: info.title

    val state: AgentSessionState get() = info.state

    val needsHistory: Boolean get() = !historyRequested && (!historyLoaded || transcript.needsHistory)

    fun markWorking(): AgentChatSession = copy(
        info = info.copy(state = AgentSessionState.WORKING),
        transcript = transcript.copy(sessionState = AgentSessionState.WORKING),
    )
}
