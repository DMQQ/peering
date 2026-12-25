package pl.dmq.peering.session.agent

import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import pl.dmq.peering.session.agent.changes.AgentChangesByChat
import pl.dmq.peering.session.agent.changes.AgentChangesReducer
import pl.dmq.peering.session.agent.github.AgentGitHubByChat
import pl.dmq.peering.session.agent.github.AgentGitHubReducer
import pl.dmq.peering.session.agent.guard.AgentGuard
import pl.dmq.peering.wire.AgentEvent
import pl.dmq.peering.wire.AgentGitHubAction
import pl.dmq.peering.wire.AgentPermissionMode
import pl.dmq.peering.wire.AgentRequest
import pl.dmq.peering.wire.AgentRoutine
import pl.dmq.peering.wire.decoded
import pl.dmq.peering.wire.AgentResumableSession

/**
 * The agent chat screen's state, driven by Mac events and user intents. Folder listings are not chat state: they go to [browseEvents], which the
 * folder picker reads while it is open.
 */
class AgentChat(
    private val decisionsOnly: () -> Boolean = { false },
    /** Null where nothing is stored, as in a test that does not look at caps. */
    val guard: AgentGuard? = null,
    private val send: (AgentRequest) -> Unit,
) {
    private val mutableState = MutableStateFlow(AgentChatState())
    private val mutableBrowse = MutableSharedFlow<AgentEvent>(extraBufferCapacity = BROWSE_BUFFER)

    private val mutableResumable = MutableStateFlow<List<AgentResumableSession>?>(null)

    private val mutableChanges = MutableStateFlow<AgentChangesByChat>(emptyMap())

    private val mutableRoutines = MutableStateFlow<List<AgentRoutine>?>(null)

    private val mutableRoutineFailure = MutableStateFlow<String?>(null)

    private val mutableGitHub = MutableStateFlow<AgentGitHubByChat>(emptyMap())

    private val mutablePeeks = MutableStateFlow<Map<String, TranscriptState>>(emptyMap())

    /** True from a routine request until the Mac answers it, so a failure with no chat is read as the answer to it. */
    private var awaitingRoutines = false

    val state: StateFlow<AgentChatState> = mutableState.asStateFlow()

    /** Every routine on the Mac; null until it has listed them. */
    val routines: StateFlow<List<AgentRoutine>?> = mutableRoutines.asStateFlow()

    /** Why the Mac refused the last routine request; cleared by the next one. */
    val routineFailure: StateFlow<String?> = mutableRoutineFailure.asStateFlow()

    /** What git says about each chat's folder, and the commit or push in flight. */
    val changes: StateFlow<AgentChangesByChat> = mutableChanges.asStateFlow()

    val github: StateFlow<AgentGitHubByChat> = mutableGitHub.asStateFlow()

    /** The read-only conversations looked at without continuing them, by CLI session id. */
    val peeks: StateFlow<Map<String, TranscriptState>> = mutablePeeks.asStateFlow()

    /** Conversations started on the computer that a chat can continue; null until the host has listed them. */
    val resumable: StateFlow<List<AgentResumableSession>?> = mutableResumable.asStateFlow()

    /** The Mac's folder listings, failures and waiting notes. Nothing is buffered for a picker that is not open. */
    val browseEvents: SharedFlow<AgentEvent> = mutableBrowse.asSharedFlow()

    fun onEvent(event: AgentEvent) {
        if (event is AgentEvent.Resumable) {
            mutableResumable.value = event.decoded()
            return
        }
        if (event is AgentEvent.Routines) {
            mutableRoutines.value = event.decoded()
            mutableRoutineFailure.value = null
            awaitingRoutines = false
            return
        }
        if (event is AgentEvent.Failed && event.sessionID == null && awaitingRoutines) {
            mutableRoutineFailure.value = event.message
            awaitingRoutines = false
            return
        }
        if (event is AgentEvent.ResumablePeek) return onPeek(event)
        AgentGitHubReducer.onEvent(mutableGitHub.value, event)?.let {
            mutableGitHub.value = it
            return
        }
        AgentChangesReducer.onEvent(mutableChanges.value, event)?.let {
            mutableChanges.value = it
            return
        }
        if (event is AgentEvent.Failed && refuseWaitingWork(event)) return
        if (event is AgentEvent.UsageChanged) guard?.onUsage(event.usage)
        if (event is AgentEvent.Closed) mutableChanges.value = AgentChangesReducer.forget(mutableChanges.value, event.sessionID)
        if (event.isBrowseEvent()) {
            mutableBrowse.tryEmit(event)
            return
        }
        commit(AgentChatReducer.onEvent(mutableState.value, event))
        // The computer keeps no alert preference for a phone it has not met, nor any cap, so each listing is followed by them.
        if (event is AgentEvent.Snapshot) {
            sendAlertPreference()
            guard?.onListing(event.sessions.mapTo(mutableSetOf()) { it.id })
        }
    }

    fun sendAlertPreference() {
        send(AgentRequest.SetAlertPreference(decisionsOnly()))
    }

    fun list() {
        send(AgentRequest.ListSessions)
    }

    fun start(agentID: String, directory: String?) {
        send(AgentRequest.Start(agentID, directory))
    }

    /** Drops the older turns of every conversation. The computer holds them, and a replay brings them back. */
    fun trimMemory() {
        val state = mutableState.value
        val trimmed = state.sessions.map { it.copy(transcript = TranscriptReducer.trimForMemoryPressure(it.transcript)) }
        if (trimmed != state.sessions) mutableState.value = state.copy(sessions = trimmed)
    }

    fun select(sessionID: String) {
        commit(AgentChatIntents.select(mutableState.value, sessionID))
    }

    fun prompt(text: String) {
        commit(AgentChatIntents.prompt(mutableState.value, text))
    }

    fun approve(approvalID: String, answer: ApprovalAnswer) {
        commit(AgentChatIntents.approve(mutableState.value, approvalID, answer))
    }

    /**
     * Answers an ask in any chat, not only the selected one, for a notification button. False when the chat or the ask is
     * gone: it was answered on the computer or another phone, and sending would only be ignored.
     */
    fun answer(sessionID: String, approvalID: String, answer: ApprovalAnswer): Boolean {
        val session = mutableState.value.session(sessionID) ?: return false
        val request = answerRequest(sessionID, pendingApprovals(session.transcript.rows), approvalID, answer) ?: return false
        send(request)
        return true
    }

    fun unqueue(sessionID: String, index: Int) {
        commit(AgentChatIntents.unqueue(mutableState.value, sessionID, index))
    }

    /** Sends on the first message a cap held back. */
    fun releaseHeld(sessionID: String) {
        send(AgentRequest.ReleaseHeld(sessionID))
    }

    /** Allows a plan still waiting, optionally letting edits through for the rest of the turn. */
    fun approvePlan(sessionID: String, approvalID: String, acceptEditsForTurn: Boolean) {
        val session = mutableState.value.session(sessionID) ?: return
        if (pendingApprovals(session.transcript.rows).none { it.approvalID == approvalID }) return
        send(AgentRequest.ApprovePlan(sessionID, approvalID, acceptEditsForTurn))
    }

    /** Keeps a quiet conversation in history and closes anything else, so ending a chat loses nothing said in it. */
    fun end(sessionID: String) {
        val session = mutableState.value.session(sessionID) ?: return
        when (AgentEndAction.choose(session)) {
            AgentEndAction.PAUSE -> pause(sessionID)
            AgentEndAction.CLOSE -> send(AgentRequest.Close(sessionID))
        }
    }

    /** A chat left before anything was said is closed rather than listed. */
    fun closeIfUnused(sessionID: String) {
        val session = mutableState.value.session(sessionID) ?: return
        if (session.historyLoaded && session.transcript.rows.isEmpty() && session.queue.isEmpty()) {
            send(AgentRequest.Close(sessionID))
        }
    }

    fun peek(cliSessionID: String) {
        send(AgentRequest.PeekResumable(cliSessionID))
    }

    fun loadGitHub(sessionID: String) {
        send(AgentRequest.GitHub(sessionID))
    }

    fun performGitHub(sessionID: String, action: AgentGitHubAction) {
        val next = AgentGitHubReducer.asked(mutableGitHub.value, sessionID, action) ?: return
        mutableGitHub.value = next
        send(AgentRequest.GitHubAction(sessionID, action))
    }

    fun interrupt() {
        mutableState.value.selectedSessionID?.let { send(AgentRequest.Interrupt(it)) }
    }

    fun close() {
        mutableState.value.selectedSessionID?.let { send(AgentRequest.Close(it)) }
    }

    /** Names the chat on this phone only: the computer's title still says what it runs. Blank names are ignored. */
    fun rename(sessionID: String, name: String) {
        val trimmed = name.trim()
        val session = mutableState.value.session(sessionID)
        if (trimmed.isNotEmpty() && session != null) {
            mutableState.value = mutableState.value.replacingSession(session.copy(renamedTo = trimmed))
        }
    }

    /** Stops the chat's process and keeps its conversation; the next prompt picks it up. */
    fun pause(sessionID: String) {
        send(AgentRequest.Pause(sessionID))
    }

    fun listRoutines() = sendRoutineRequest(AgentRequest.ListRoutines)

    fun saveRoutine(routine: AgentRoutine) = sendRoutineRequest(AgentRequest.SaveRoutine(routine))

    fun deleteRoutine(id: String) = sendRoutineRequest(AgentRequest.DeleteRoutine(id))

    fun runRoutineNow(id: String) = sendRoutineRequest(AgentRequest.RunRoutineNow(id))

    private fun sendRoutineRequest(request: AgentRequest) {
        awaitingRoutines = true
        mutableRoutineFailure.value = null
        send(request)
    }

    fun listResumable() {
        send(AgentRequest.ListResumable)
    }

    fun resume(session: AgentResumableSession) {
        send(AgentRequest.Resume(session.agentID, session.cliSessionID))
    }

    fun setModel(sessionID: String, model: String?) {
        send(AgentRequest.SetModel(sessionID, model))
    }

    fun setPermissionMode(sessionID: String, mode: AgentPermissionMode) {
        send(AgentRequest.SetPermissionMode(sessionID, mode))
    }

    /** Asks the Mac to list [path], or its home folder when null. */
    fun browse(path: String?) {
        send(AgentRequest.Browse(path))
    }

    /** Asks for the folder's git state; the answer arrives as an event. */
    fun loadChanges(sessionID: String) {
        mutableChanges.value = AgentChangesReducer.askedForChanges(mutableChanges.value, sessionID)
        send(AgentRequest.Changes(sessionID))
    }

    /** Commits exactly [paths] (relative to the chat's folder); one commit or push runs at a time per chat. */
    fun commitChanges(sessionID: String, paths: List<String>, message: String) {
        val next = AgentChangesReducer.askedToCommit(mutableChanges.value, sessionID) ?: return
        mutableChanges.value = next
        send(AgentRequest.Commit(sessionID, paths, message))
    }

    fun pushChanges(sessionID: String) {
        val next = AgentChangesReducer.askedToPush(mutableChanges.value, sessionID) ?: return
        mutableChanges.value = next
        send(AgentRequest.Push(sessionID))
    }

    private fun refuseWaitingWork(event: AgentEvent.Failed): Boolean {
        val sessionID = event.sessionID ?: return false
        val git = AgentChangesReducer.refused(mutableChanges.value, sessionID, event.message)
        val hub = AgentGitHubReducer.refused(mutableGitHub.value, sessionID, event.message)
        git?.let { mutableChanges.value = it }
        hub?.let { mutableGitHub.value = it }
        return git != null || hub != null
    }

    private fun onPeek(event: AgentEvent.ResumablePeek) {
        val read = TranscriptReducer.replay(TranscriptState(), event.events, isLast = true, truncatedAtFront = false)
        mutablePeeks.value = mutablePeeks.value + (event.cliSessionID to read)
    }

    private fun commit(step: AgentChatStep) {
        mutableState.value = step.state
        step.requests.forEach(send)
    }

    private fun AgentEvent.isBrowseEvent(): Boolean =
        this is AgentEvent.Directory || this is AgentEvent.BrowseFailure || this is AgentEvent.BrowseWaiting

    private companion object {
        const val BROWSE_BUFFER = 16
    }
}
