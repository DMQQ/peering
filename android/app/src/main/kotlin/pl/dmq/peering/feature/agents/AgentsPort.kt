package pl.dmq.peering.feature.agents

import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.StateFlow
import pl.dmq.peering.session.agent.AgentChatState
import pl.dmq.peering.session.agent.ApprovalAnswer
import pl.dmq.peering.session.agent.TranscriptState
import pl.dmq.peering.session.agent.github.AgentGitHubByChat
import pl.dmq.peering.session.agent.changes.AgentChangesByChat
import pl.dmq.peering.session.preview.PreviewProxyClient
import pl.dmq.peering.wire.AgentEvent
import pl.dmq.peering.wire.AgentGitHubAction
import pl.dmq.peering.wire.AgentPermissionMode
import pl.dmq.peering.wire.AgentResumableSession
import pl.dmq.peering.wire.AgentRoutine
import pl.dmq.peering.wire.AgentSpendingCap

/**
 * What the agents screens ask of the session layer. The session controller implements it by sending the matching
 * request. [browseEvents] carries the Mac's folder listings and failures, for the [FolderPicker].
 */
interface AgentsPort {
    val chats: StateFlow<AgentChatState>

    /** Whether the computer is answering right now. */
    val reachable: Flow<Boolean> get() = flowOf(true)

    /** Conversations started on the computer that a chat can continue; null until listed. */
    val resumable: StateFlow<List<AgentResumableSession>?>

    val browseEvents: Flow<AgentEvent>

    /** Every routine on the computer; null until it has listed them. */
    val routines: StateFlow<List<AgentRoutine>?>

    /** Why the computer refused the last routine request. */
    val routineFailure: StateFlow<String?>

    /** False for a host that does not run routines, so nothing about them is offered. */
    val routinesOffered: Boolean

    /** What git says about each chat's folder, and the commit or push in flight. */
    val changes: StateFlow<AgentChangesByChat>

    /** What GitHub says about each chat's branch, and the action in flight. */
    val github: StateFlow<AgentGitHubByChat>

    /** Conversations looked at without continuing them, by CLI session id. */
    val peeks: StateFlow<Map<String, TranscriptState>>

    /** Each chat's spending cap. */
    val caps: StateFlow<Map<String, AgentSpendingCap>>

    /** Five-hour warnings the person closed. */
    val dismissedWarnings: StateFlow<Set<String>>

    /** The web preview's way to the computer's loopback; null where the preview is not offered. */
    val preview: PreviewProxyClient?

    fun list()

    fun start(agentID: String, directory: String?)

    fun select(sessionID: String)

    fun close(sessionID: String)

    fun prompt(sessionID: String, text: String)

    /** Names the chat on this phone only. */
    fun rename(sessionID: String, name: String)

    fun approve(sessionID: String, approvalID: String, answer: ApprovalAnswer)

    fun interrupt(sessionID: String)

    fun pause(sessionID: String)

    fun listResumable()

    fun resume(session: AgentResumableSession)

    fun setPermissionMode(sessionID: String, mode: AgentPermissionMode)

    fun setModel(sessionID: String, model: String?)

    /** Asks the Mac to list [path], or its home folder when null. */
    fun browse(path: String?)

    fun loadChanges(sessionID: String)

    fun commitChanges(sessionID: String, paths: List<String>, message: String)

    fun pushChanges(sessionID: String)

    fun listRoutines()

    fun saveRoutine(routine: AgentRoutine)

    fun deleteRoutine(id: String)

    fun runRoutineNow(id: String)

    /** Keeps a quiet conversation in history and closes anything else. */
    fun end(sessionID: String)

    fun closeIfUnused(sessionID: String)

    fun unqueue(sessionID: String, index: Int)

    fun releaseHeld(sessionID: String)

    fun approvePlan(sessionID: String, approvalID: String, acceptEditsForTurn: Boolean)

    fun setSpendingCap(sessionID: String, cap: AgentSpendingCap?)

    fun dismissWarning(key: String)

    fun peek(cliSessionID: String)

    fun loadGitHub(sessionID: String)

    fun performGitHub(sessionID: String, action: AgentGitHubAction)
}
